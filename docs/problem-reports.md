# Problem reports

When Miscord breaks (a panic in the core, or an error in the app that nothing
caught), what went wrong is kept on the device, in a `reports` folder beside
the log. Before anything is written down, it is scrubbed of message text,
names, room and user IDs, servers, addresses and tokens. On the next start,
and in Settings → About, the person sees each report in full, can edit it, and
then chooses what happens to it: send it to Miscord's collector, post it as a
GitHub issue, or delete it. Sending without asking is a setting, and it is off
by default.

## The collector (for maintainers)

The collector is anything that accepts Sentry's protocol. GlitchTip is open
source and the one meant here; Sentry itself works too. Release builds learn
where it is from the `PROBLEMS_DSN` secret. Without the secret, the app offers
only the GitHub issue.

1. **Get a DSN.** Either use hosted GlitchTip at
   [app.glitchtip.com](https://app.glitchtip.com) or run your own.
   - Create an organization.
   - Create a project in it. Name it `miscord`, and pick "Other" as the
     platform.
   - Open the project's settings → **Client Keys (DSN)** and copy the DSN. It
     looks like `https://<key>@glitchtip.example.org/<project number>`.
2. **Set the secret** in the repository. In GitHub, go to Settings → Secrets
   and variables → Actions → New repository secret, name it `PROBLEMS_DSN`, and
   paste the DSN. Or set it from a terminal:

   ```sh
   gh secret set PROBLEMS_DSN --repo SuperFes/Miscord
   ```

   (It asks for the value, so the value stays out of your shell history.)
3. **The next release has it.** `release.yml` passes the secret to every build
   as `--dart-define=PROBLEMS_DSN=…`. That includes the Debian build, which
   reads it from the environment. Builds made before the secret was set keep
   offering only the GitHub issue.

A DSN is not a password: every copy of the app carries it, as with any app
that uses Sentry. All it lets anyone do is send reports to that project. If it
is abused, make a new key in GlitchTip, delete the old one, and update the
secret.

For a build of your own:

```sh
flutter build linux --release --dart-define=PROBLEMS_DSN=https://<key>@glitchtip.example.org/1
```

## When Miscord is slow: the profile AppImage

While Miscord's young, each release has a second AppImage for x86_64 Linux,
`Miscord-<version>-x86_64-profile.AppImage`. It's built in Flutter's profile
mode, so it's almost as fast as the regular one, and Dart DevTools can connect
to it to show what's using the CPU and what keeps redrawing. It updates itself
to the next profile AppImage, not to the regular one.

1. Run it from a terminal. Near the start it prints a line like
   `The Dart VM service is listening on http://127.0.0.1:41234/AbCdEf=/`.
2. Open DevTools for that address. With a Flutter SDK, run
   `dart devtools http://127.0.0.1:41234/AbCdEf=/`. It opens in the browser.
3. When it's slow, record for 10–20 seconds:
   - **CPU Profiler**: Record, then Stop. Shows which code is busy.
   - **Performance**: shows each frame, and with "Track widget builds" on,
     which widgets were rebuilt.
4. Export the recording (the download button) and attach it to the issue.

The address lets programs on the same computer reach into Miscord, so it only
listens on 127.0.0.1, and it ends with a secret token. Don't share the address
itself.
