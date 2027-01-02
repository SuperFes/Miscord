#include "my_application.h"

#include <string>

#include "scale_fix.h"
#include "kde_title_bar.h"
#include "taskbar_icon.h"
#include "video_texture.h"

#include <dlfcn.h>
#include <flutter_linux/flutter_linux.h>
#include <glib-unix.h>
#include <signal.h>

#include <cstring>

#include "flutter/generated_plugin_registrant.h"

// The sites' own players in web pages (linux/web), when libmiscord_web.so
// was built, beside us, and WPE WebKit is on this system to load it with.
// Without it Dart finds no "miscord/web", and cards open on the site.
// It sits in lib/ beside the executable: the bundle's own lib/, and in
// the AppImage usr/bin/lib/, where linuxdeploy leaves it be (in usr/lib
// it would go looking for WPE WebKit, which the build machine hasn't got).
static void web_pages_register(FlView* view) {
  void* lib = nullptr;
  g_autofree gchar* exe = g_file_read_link("/proc/self/exe", nullptr);
  if (exe != nullptr) {
    g_autofree gchar* dir = g_path_get_dirname(exe);
    g_autofree gchar* path =
        g_build_filename(dir, "lib", "libmiscord_web.so", nullptr);
    lib = dlopen(path, RTLD_NOW | RTLD_LOCAL);
  }
  // A distro's package, with it in the system's library folders.
  if (lib == nullptr) {
    lib = dlopen("libmiscord_web.so", RTLD_NOW | RTLD_LOCAL);
  }
  if (lib == nullptr) {
    g_debug("web pages: %s", dlerror());
    return;
  }
  auto start = reinterpret_cast<void (*)(FlPluginRegistry*)>(
      dlsym(lib, "miscord_web_register"));
  if (start != nullptr) start(FL_PLUGIN_REGISTRY(view));
}

struct _MyApplication {
  GtkApplication parent_instance;
  char** dart_entrypoint_arguments;
  FlMethodChannel* window_channel;
  GtkWindow* window;
  // Flutter's view; on Wayland it draws into a subsurface of the window's.
  GtkWidget* view;
  // "miscord/incoming": Matrix links Miscord was opened with.
  FlMethodChannel* incoming_channel;
  // Links waiting for Dart to ask for them ("take"), and whether it has.
  GPtrArray* pending_links;
  gboolean dart_ready;
  // Closing the window hides it, while the system tray has Miscord
  // (lib/src/tray.dart says so).
  gboolean close_to_tray;
  // Launched with --hidden (at login): the window stays hidden until Dart
  // shows it, which it does when there's no tray to bring it back from.
  gboolean start_hidden;
  // Quitting, once Dart has done what it does first (leaving a call).
  gboolean quitting;
};

G_DEFINE_TYPE(MyApplication, my_application, GTK_TYPE_APPLICATION)

// Called when first Flutter frame received.
static void first_frame_cb(MyApplication* self, FlView* view) {
  if (!self->start_hidden) gtk_widget_show(gtk_widget_get_toplevel(GTK_WIDGET(view)));
}

// How long Dart has to get ready to quit (lib/src/tray.dart's quitGrace,
// and a little more) before Miscord quits anyway.
static const guint kQuitWaitMs = 3000;

// Marks @widget and everything in it as needing layout, so laying it out
// reaches Flutter's renderer, which GTK would skip as nothing's changed size.
static void needs_layout(GtkWidget* widget, gpointer) {
  gtk_widget_queue_resize_no_redraw(widget);
  if (GTK_IS_CONTAINER(widget)) {
    gtk_container_forall(GTK_CONTAINER(widget), needs_layout, nullptr);
  }
}

// Lays Flutter's view out again where it is, for its renderer to look at the
// window's Wayland surface. On Wayland it draws into a subsurface of it,
// which GTK drops when the window hides and makes anew when it's shown; the
// renderer only looks again when it's mapped or laid out, and as the window
// comes back it's mapped before GTK has made the new surface, and not laid
// out at all at the same size: it stayed without a subsurface, and the
// window came back black. Laid out once hidden, it lets go of the old one,
// which quitting could otherwise crash drawing into; once shown, it makes a
// new one and asks Flutter for a frame to put in it.
static void relayout_view(MyApplication* self) {
  if (self->view == nullptr) return;
  GtkAllocation allocation;
  gtk_widget_get_allocation(self->view, &allocation);
  needs_layout(self->view, nullptr);
  GtkRequisition minimum;
  gtk_widget_get_preferred_size(self->view, &minimum, nullptr);
  gtk_widget_size_allocate(self->view, &allocation);
}

static void hide_window(MyApplication* self) {
  if (self->window == nullptr) return;
  gtk_widget_hide(GTK_WIDGET(self->window));
  relayout_view(self);
}

static gboolean quit_now(gpointer user_data) {
  g_application_quit(G_APPLICATION(user_data));
  return G_SOURCE_REMOVE;
}

static void quitting_cb(GObject* object, GAsyncResult* result,
                        gpointer user_data) {
  // Whatever Dart answered (or failed to), it's done.
  FlMethodResponse* response = fl_method_channel_invoke_method_finish(
      FL_METHOD_CHANNEL(object), result, nullptr);
  g_clear_object(&response);
  quit_now(user_data);
}

// Quits once Dart has done what it does first, such as leaving a call so
// the others see us go at once: the window goes straight away, and Miscord
// quits when Dart answers, or after kQuitWaitMs whatever.
static void request_quit(MyApplication* self) {
  if (self->quitting) return;
  self->quitting = TRUE;
  hide_window(self);
  if (self->window_channel == nullptr) {
    quit_now(self);
    return;
  }
  g_timeout_add(kQuitWaitMs, quit_now, self);
  fl_method_channel_invoke_method(self->window_channel, "quitting", nullptr,
                                  nullptr, quitting_cb, self);
}

// Closing the window while the tray has Miscord only hides it; otherwise
// it quits, Dart first.
static gboolean delete_event_cb(GtkWidget* window, GdkEvent* event,
                                gpointer user_data) {
  MyApplication* self = MY_APPLICATION(user_data);
  if (self->close_to_tray) {
    hide_window(self);
  } else {
    request_quit(self);
  }
  return TRUE;
}

// Asked to stop (logging out, shutting down, `kill`): as closing the window
// with nothing to hide in.
static gboolean terminate_cb(gpointer user_data) {
  request_quit(MY_APPLICATION(user_data));
  return G_SOURCE_CONTINUE;
}

// Shows the window, raised. On Wayland a token from whatever asked (the
// tray's host) lets it take the focus.
static void show_window(MyApplication* self, const char* token) {
  if (self->window == nullptr) return;
  self->start_hidden = FALSE;
  if (token != nullptr && token[0] != '\0') {
    gtk_window_set_startup_id(self->window, token);
  }
  gtk_widget_show(GTK_WIDGET(self->window));
  gtk_window_present(self->window);
  relayout_view(self);
}

// An icon installed beside the executable in data/icons.
static std::string icon_path(const char* name) {
  g_autofree gchar* exe = g_file_read_link("/proc/self/exe", nullptr);
  g_autofree gchar* dir = g_path_get_dirname(exe != nullptr ? exe : ".");
  g_autofree gchar* path = g_build_filename(dir, "data", "icons", name, nullptr);
  return path;
}

// Only Miscord's app icons, by file name: app-icon.png, app-icon-ink.png.
static bool is_app_icon(const char* name) {
  return g_str_has_prefix(name, "app-icon") && g_str_has_suffix(name, ".png") &&
         strchr(name, '/') == nullptr;
}

// "miscord/window": setTitle, for the unread count in the title;
// setTitleBar, Plasma's title bar in a colour scheme of ours;
// setWindowIcon, the app icon picked in the settings (a file in data/icons);
// for the system tray, show (with an activation token, or null), hide,
// visible, quit, setCloseToTray and startedHidden; copyImage, a PNG file
// put on the clipboard as a picture.
static void window_method_cb(FlMethodChannel* channel, FlMethodCall* call,
                             gpointer user_data) {
  MyApplication* self = MY_APPLICATION(user_data);
  GtkWindow* window = self->window;
  g_autoptr(FlMethodResponse) response = nullptr;
  FlValue* args = fl_method_call_get_args(call);
  const char* name = fl_method_call_get_name(call);
  if (strcmp(name, "show") == 0) {
    show_window(self, fl_value_get_type(args) == FL_VALUE_TYPE_STRING
                          ? fl_value_get_string(args)
                          : nullptr);
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(nullptr));
  } else if (strcmp(name, "hide") == 0) {
    hide_window(self);
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(nullptr));
  } else if (strcmp(name, "visible") == 0) {
    g_autoptr(FlValue) visible =
        fl_value_new_bool(gtk_widget_get_visible(GTK_WIDGET(window)));
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(visible));
  } else if (strcmp(name, "quit") == 0) {
    g_application_quit(G_APPLICATION(self));
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(nullptr));
  } else if (strcmp(name, "setCloseToTray") == 0 &&
             fl_value_get_type(args) == FL_VALUE_TYPE_BOOL) {
    self->close_to_tray = fl_value_get_bool(args);
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(nullptr));
  } else if (strcmp(name, "startedHidden") == 0) {
    g_autoptr(FlValue) hidden = fl_value_new_bool(self->start_hidden);
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(hidden));
  } else if (strcmp(fl_method_call_get_name(call), "setTitle") == 0 &&
      fl_value_get_type(args) == FL_VALUE_TYPE_STRING) {
    gtk_window_set_title(window, fl_value_get_string(args));
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(nullptr));
  } else if (strcmp(name, "setTitleBar") == 0 &&
             fl_value_get_type(args) == FL_VALUE_TYPE_MAP) {
    // Plasma's title bar in the theme's colours: a .colors file of ours.
    FlValue* scheme = fl_value_lookup_string(args, "kdeColorScheme");
    if (scheme != nullptr && fl_value_get_type(scheme) == FL_VALUE_TYPE_STRING) {
      kde_title_bar_set(window, fl_value_get_string(scheme));
    }
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(nullptr));
  } else if (strcmp(fl_method_call_get_name(call), "setWindowIcon") == 0 &&
             fl_value_get_type(args) == FL_VALUE_TYPE_STRING &&
             is_app_icon(fl_value_get_string(args))) {
    taskbar_icon_set(window, icon_path(fl_value_get_string(args)).c_str());
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(nullptr));
  } else if (strcmp(name, "copyImage") == 0 &&
             fl_value_get_type(args) == FL_VALUE_TYPE_STRING) {
    // A picture copied from the viewer, as a picture: the clipboard
    // package's Linux side copies files only. Read from the PNG the app
    // wrote; GTK keeps offering it while we run.
    g_autoptr(GError) error = nullptr;
    g_autoptr(GdkPixbuf) pixbuf =
        gdk_pixbuf_new_from_file(fl_value_get_string(args), &error);
    if (pixbuf != nullptr) {
      gtk_clipboard_set_image(gtk_clipboard_get(GDK_SELECTION_CLIPBOARD),
                              pixbuf);
    } else {
      g_warning("copyImage: %s", error->message);
    }
    g_autoptr(FlValue) copied = fl_value_new_bool(pixbuf != nullptr);
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(copied));
  } else if (strcmp(name, "setFullscreen") == 0 &&
             fl_value_get_type(args) == FL_VALUE_TYPE_BOOL) {
    // A player's fullscreen button (web pages, linux/web).
    if (fl_value_get_bool(args)) {
      gtk_window_fullscreen(window);
    } else {
      gtk_window_unfullscreen(window);
    }
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(nullptr));
  } else {
    response = FL_METHOD_RESPONSE(fl_method_not_implemented_response_new());
  }
  fl_method_call_respond(call, response, nullptr);
}

// A Matrix link: matrix: URIs (the desktop file's scheme handler) and
// matrix.to.
static bool is_matrix_link(const char* arg) {
  return g_ascii_strncasecmp(arg, "matrix:", 7) == 0 ||
         g_ascii_strncasecmp(arg, "https://matrix.to/", 18) == 0;
}

// Hands a link to Dart, or keeps it until Dart asks.
static void send_link(MyApplication* self, const char* link) {
  if (self->dart_ready && self->incoming_channel != nullptr) {
    g_autoptr(FlValue) value = fl_value_new_string(link);
    fl_method_channel_invoke_method(self->incoming_channel, "link", value,
                                    nullptr, nullptr, nullptr);
  } else {
    g_ptr_array_add(self->pending_links, g_strdup(link));
  }
}

// "miscord/incoming": take, the links that came before Dart listened, as
// [{kind: "link", value: <link>}].
static void incoming_method_cb(FlMethodChannel* channel, FlMethodCall* call,
                               gpointer user_data) {
  MyApplication* self = MY_APPLICATION(user_data);
  g_autoptr(FlMethodResponse) response = nullptr;
  if (strcmp(fl_method_call_get_name(call), "take") == 0) {
    g_autoptr(FlValue) list = fl_value_new_list();
    for (guint i = 0; i < self->pending_links->len; i++) {
      FlValue* item = fl_value_new_map();
      fl_value_set_string_take(item, "kind", fl_value_new_string("link"));
      fl_value_set_string_take(
          item, "value",
          fl_value_new_string(static_cast<const char*>(
              g_ptr_array_index(self->pending_links, i))));
      fl_value_append_take(list, item);
    }
    g_ptr_array_set_size(self->pending_links, 0);
    self->dart_ready = TRUE;
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(list));
  } else {
    response = FL_METHOD_RESPONSE(fl_method_not_implemented_response_new());
  }
  fl_method_call_respond(call, response, nullptr);
}

// Implements GApplication::activate.
static void my_application_activate(GApplication* application) {
  MyApplication* self = MY_APPLICATION(application);

  // Opened again while running: show the window there is, hidden or not.
  if (self->window != nullptr) {
    show_window(self, nullptr);
    return;
  }

  GtkWindow* window =
      GTK_WINDOW(gtk_application_window_new(GTK_APPLICATION(application)));
  self->window = window;
  gtk_window_set_default_size(window, 1280, 720);

  // If you want to use a header bar, uncomment the following lines.
  // Header bars are commonly used in GNOME based desktop environments and
  // allow additional widgets to be added to the title bar.
  // See https://docs.gtk.org/gtk3/class.HeaderBar.html
  // GtkHeaderBar* header_bar = GTK_HEADER_BAR(gtk_header_bar_new());
  // gtk_widget_show(GTK_WIDGET(header_bar));
  // gtk_header_bar_set_show_close_button(header_bar, TRUE);
  // gtk_window_set_titlebar(window, GTK_WIDGET(header_bar));

  gtk_window_set_title(window, "Miscord");
  // The default icon until the app says which was picked.
  taskbar_icon_set(window, icon_path("app-icon.png").c_str());

  g_autoptr(FlDartProject) project = fl_dart_project_new();
  fl_dart_project_set_dart_entrypoint_arguments(
      project, self->dart_entrypoint_arguments);

  FlView* view = fl_view_new(project);
  self->view = GTK_WIDGET(view);
  GdkRGBA background_color;
  // Background defaults to black, override it here if necessary, e.g. #00000000
  // for transparent.
  gdk_rgba_parse(&background_color, "#000000");
  fl_view_set_background_color(view, &background_color);
  gtk_widget_show(GTK_WIDGET(view));
  gtk_container_add(GTK_CONTAINER(window), GTK_WIDGET(view));

  // Ours before Flutter's, which the view connects as it's realized and
  // which quits, stopping the signal: ours hides to the tray instead, or
  // quits once Dart has left any call, and stops it in turn.
  g_signal_connect(window, "delete-event", G_CALLBACK(delete_event_cb), self);

  // Show the window when Flutter renders.
  // Requires the view to be realized so we can start rendering.
  g_signal_connect_swapped(view, "first-frame", G_CALLBACK(first_frame_cb),
                           self);
  gtk_widget_realize(GTK_WIDGET(view));

  fl_register_plugins(FL_PLUGIN_REGISTRY(view));
  video_textures_register(view);
  web_pages_register(view);

  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  self->window_channel = fl_method_channel_new(
      fl_engine_get_binary_messenger(fl_view_get_engine(view)),
      "miscord/window", FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(
      self->window_channel, window_method_cb, self, nullptr);
  g_unix_signal_add(SIGTERM, terminate_cb, self);
  self->incoming_channel = fl_method_channel_new(
      fl_engine_get_binary_messenger(fl_view_get_engine(view)),
      "miscord/incoming", FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(
      self->incoming_channel, incoming_method_cb, self, nullptr);

  gtk_widget_grab_focus(GTK_WIDGET(view));
}

// Implements GApplication::local_command_line.
static gboolean my_application_local_command_line(GApplication* application,
                                                  gchar*** arguments,
                                                  int* exit_status) {
  MyApplication* self = MY_APPLICATION(application);
  // Strip out the first argument as it is the binary name.
  self->dart_entrypoint_arguments = g_strdupv(*arguments + 1);
  for (gchar** arg = *arguments + 1; *arg != nullptr; arg++) {
    if (strcmp(*arg, "--hidden") == 0) self->start_hidden = TRUE;
  }
  // GApplication goes on to command_line: here, or in the copy already
  // running, which this one then hands its arguments to and leaves.
  return FALSE;
}

// Implements GApplication::command_line: from this launch, or a later one
// (a link opened in a browser starts `miscord matrix:…`).
static int my_application_command_line(GApplication* application,
                                       GApplicationCommandLine* command_line) {
  MyApplication* self = MY_APPLICATION(application);
  gint argc = 0;
  g_auto(GStrv) argv =
      g_application_command_line_get_arguments(command_line, &argc);
  gboolean hidden = FALSE;
  for (gint i = 1; i < argc; i++) {
    if (is_matrix_link(argv[i])) send_link(self, argv[i]);
    if (strcmp(argv[i], "--hidden") == 0) hidden = TRUE;
  }
  // Started at login while already running: leave the window be.
  if (hidden && self->window != nullptr) return 0;
  g_application_activate(application);
  return 0;
}

// Implements GApplication::startup.
static void my_application_startup(GApplication* application) {
  G_APPLICATION_CLASS(my_application_parent_class)->startup(application);
  scale_fix_install();
}

// Implements GApplication::shutdown.
static void my_application_shutdown(GApplication* application) {
  // MyApplication* self = MY_APPLICATION(object);

  // Perform any actions required at application shutdown.

  G_APPLICATION_CLASS(my_application_parent_class)->shutdown(application);
}

// Implements GObject::dispose.
static void my_application_dispose(GObject* object) {
  MyApplication* self = MY_APPLICATION(object);
  g_clear_pointer(&self->dart_entrypoint_arguments, g_strfreev);
  g_clear_object(&self->window_channel);
  g_clear_object(&self->incoming_channel);
  g_clear_pointer(&self->pending_links, g_ptr_array_unref);
  G_OBJECT_CLASS(my_application_parent_class)->dispose(object);
}

static void my_application_class_init(MyApplicationClass* klass) {
  G_APPLICATION_CLASS(klass)->activate = my_application_activate;
  G_APPLICATION_CLASS(klass)->local_command_line =
      my_application_local_command_line;
  G_APPLICATION_CLASS(klass)->command_line = my_application_command_line;
  G_APPLICATION_CLASS(klass)->startup = my_application_startup;
  G_APPLICATION_CLASS(klass)->shutdown = my_application_shutdown;
  G_OBJECT_CLASS(klass)->dispose = my_application_dispose;
}

static void my_application_init(MyApplication* self) {
  self->pending_links = g_ptr_array_new_with_free_func(g_free);
}

MyApplication* my_application_new() {
  // Set the program name to the application ID, which helps various systems
  // like GTK and desktop environments map this running application to its
  // corresponding .desktop file. This ensures better integration by allowing
  // the application to be recognized beyond its binary name.
  g_set_prgname(APPLICATION_ID);

  // One Miscord at a time, as two would share a session: launching it again
  // shows the window there is, with any link it was given. Debug builds stay
  // separate, to run beside an installed one.
#ifdef NDEBUG
  GApplicationFlags flags = G_APPLICATION_HANDLES_COMMAND_LINE;
#else
  GApplicationFlags flags = static_cast<GApplicationFlags>(
      G_APPLICATION_HANDLES_COMMAND_LINE | G_APPLICATION_NON_UNIQUE);
#endif
  return MY_APPLICATION(g_object_new(my_application_get_type(),
                                     "application-id", APPLICATION_ID, "flags",
                                     flags, nullptr));
}
