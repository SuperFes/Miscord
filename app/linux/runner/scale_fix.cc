#include "scale_fix.h"

#include <flutter_linux/flutter_linux.h>
#include <gtk/gtk.h>

// On Wayland Flutter draws each window into a subsurface, whose buffer scale
// it sets once, when it makes the subsurface (fl_subsurface_egl.cc), and
// never again. Moved from a screen of scale 2 (a 4K screen at 150%, say) to
// one of scale 1, the window renders at the new scale but the compositor
// still reads it as scale 2: it shows at half size, in the top-left corner,
// the rest black. Flutter makes a new subsurface, at the scale there is then,
// when its renderer widget is realized again; so here, whenever a renderer's
// scale changes, it is, with FlView's own realize handler held back (it
// would start the engine again).

static const char kScaleKey[] = "miscord-scale-fix";

static bool is_subsurface_renderer(GObject* object) {
  GType type = g_type_from_name("FlViewRendererSubsurface");
  return type != 0 && G_TYPE_CHECK_INSTANCE_TYPE(object, type);
}

// Realizes the renderer again, for a new subsurface at its scale.
static gboolean renew_subsurface(gpointer data) {
  GtkWidget* renderer = GTK_WIDGET(data);
  if (!gtk_widget_get_realized(renderer) || !gtk_widget_get_mapped(renderer)) {
    return G_SOURCE_REMOVE;
  }
  guint realize = g_signal_lookup("realize", GTK_TYPE_WIDGET);
  GtkWidget* view = gtk_widget_get_ancestor(renderer, fl_view_get_type());
  GSignalMatchType match =
      static_cast<GSignalMatchType>(G_SIGNAL_MATCH_ID | G_SIGNAL_MATCH_DATA);
  if (view != nullptr) {
    g_signal_handlers_block_matched(renderer, match, realize, 0, nullptr,
                                    nullptr, view);
  }
  gtk_widget_unmap(renderer);
  gtk_widget_unrealize(renderer);
  gtk_widget_realize(renderer);
  if (view != nullptr) {
    g_signal_handlers_unblock_matched(renderer, match, realize, 0, nullptr,
                                      nullptr, view);
  }
  gtk_widget_map(renderer);
  gtk_widget_queue_resize(renderer);
  return G_SOURCE_REMOVE;
}

static void scale_changed_cb(GtkWidget* renderer, GParamSpec* pspec,
                             gpointer user_data) {
  gint scale = gtk_widget_get_scale_factor(renderer);
  gint last = GPOINTER_TO_INT(g_object_get_data(G_OBJECT(renderer), kScaleKey));
  if (scale == last) return;
  g_object_set_data(G_OBJECT(renderer), kScaleKey, GINT_TO_POINTER(scale));
  // After GTK has passed the new scale through the whole window.
  g_idle_add_full(G_PRIORITY_DEFAULT_IDLE, renew_subsurface,
                  g_object_ref(renderer), g_object_unref);
}

// Every widget's realize: the first time a renderer is, watch its scale.
// Windows Flutter makes itself (the popped-out call) come this way too.
static gboolean realize_hook(GSignalInvocationHint* hint, guint n_params,
                             const GValue* params, gpointer user_data) {
  GObject* object = G_OBJECT(g_value_get_object(&params[0]));
  if (is_subsurface_renderer(object) &&
      g_object_get_data(object, kScaleKey) == nullptr) {
    g_object_set_data(
        object, kScaleKey,
        GINT_TO_POINTER(gtk_widget_get_scale_factor(GTK_WIDGET(object))));
    g_signal_connect(object, "notify::scale-factor",
                     G_CALLBACK(scale_changed_cb), nullptr);
  }
  return TRUE;
}

void scale_fix_install() {
  g_type_ensure(GTK_TYPE_WIDGET);
  g_signal_add_emission_hook(g_signal_lookup("realize", GTK_TYPE_WIDGET), 0,
                             realize_hook, nullptr, nullptr);
}
