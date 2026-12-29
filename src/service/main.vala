// SPDX-License-Identifier: GPL-2.0-or-later

/* The background service: draws the desktop clock (while the Raven widget is
 * added and set to show it) and rings alarms (while there are any). Kept out of budgie-panel so a
 * problem here can't take the panel down, and so alarms ring while the panel
 * restarts. The widget and the applet start it; it quits when it has nothing
 * to do. */

namespace ExtendedClock {

    /* the D-Bus face of the engine */
    public class AlarmsServer : Object, AlarmsBus {
        private unowned App app;

        public AlarmsServer (App app) { this.app = app; }

        public string[] get_ringing () throws GLib.Error {
            return app.engine != null ? app.engine.ringing_ids () : new string[0];
        }
        public void snooze (string id) throws GLib.Error { app.engine?.snooze (id); }
        public void dismiss (string id) throws GLib.Error { app.engine?.dismiss (id); }
        public void test_sound (string path) throws GLib.Error { app.engine?.test_sound (path); }
    }

    public class App : Gtk.Application {
        public AlarmEngine? engine = null;
        private Notifier notifier;

        private Config cfg;
        private AlarmStore store;
        private AlarmsServer server;
        private Ticker ticker;
        private HashTable<string, ClockWindow> windows =
            new HashTable<string, ClockWindow> (str_hash, str_equal);
        private Gtk.CssProvider css = new Gtk.CssProvider ();
        private bool running = false;
        private uint sync_id = 0;
        private uint idle_quit_id = 0;

        public App () {
            Object (application_id: APP_ID, flags: ApplicationFlags.HANDLES_COMMAND_LINE);
            add_main_option ("quit", 'q', OptionFlags.NONE, OptionArg.NONE, _("Stop the running service"), null);
            server = new AlarmsServer (this);
        }

        public override bool dbus_register (DBusConnection conn, string path) throws Error {
            base.dbus_register (conn, path);
            conn.register_object<AlarmsBus> (OBJECT_PATH, server);
            return true;
        }

        protected override void startup () {
            base.startup ();
            cfg = Config.get_default ();
            store = AlarmStore.get_default ();

            var snooze = new SimpleAction ("snooze", VariantType.STRING);
            snooze.activate.connect ((a, p) => answer (p.get_string (), "snooze"));
            add_action (snooze);
            var dismiss = new SimpleAction ("dismiss", VariantType.STRING);
            dismiss.activate.connect ((a, p) => answer (p.get_string (), "dismiss"));
            add_action (dismiss);
        }

        protected override int command_line (ApplicationCommandLine cmd) {
            if (cmd.get_options_dict ().contains ("quit")) {
                quit ();
                return 0;
            }
            start ();
            return 0;
        }

        private void start () {
            if (running) { queue_idle_check (); return; }
            running = true;
            hold ();

            engine = new AlarmEngine (cfg, store);
            notifier = new Notifier ();
            notifier.answered.connect (answer);
            engine.started.connect (notify_ringing);
            engine.stopped.connect ((id) => notifier.close (id));
            engine.ringing_changed.connect (() => { server.ringing_changed (); queue_idle_check (); });

            /* this process only draws clocks, so one screen-wide sheet styles them all */
            Gtk.StyleContext.add_provider_for_screen (Gdk.Screen.get_default (), css,
                                                      Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION);
            var display = Gdk.Display.get_default ();
            display.monitor_added.connect (queue_sync);
            display.monitor_removed.connect (queue_sync);

            ticker = new Ticker (cfg.show_seconds);
            ticker.tick.connect (update_text);
            ticker.resumed.connect (() => engine.check ());

            cfg.changed.connect (refresh_desktop);
            store.changed.connect (queue_idle_check);
            refresh_desktop ();
            queue_idle_check ();
        }

        /* ---- alarms ---- */

        /* Snooze or Dismiss, from the notification or the app actions */
        private void answer (string id, string action) {
            if (engine == null) return;
            if (action == "snooze") engine.snooze (id); else engine.dismiss (id);
        }

        private void notify_ringing (Alarm a) {
            var body = a.is_timer () ? _("%s timer is up").printf (Fmt.duration (a.duration)) : a.time_text (cfg.use_24h);
            notifier.show (a.id, a.title (), body, cfg.snooze_minutes);
        }

        /* nothing to show and nothing to ring: go away until started again */
        private void queue_idle_check () {
            Timers.cancel (ref idle_quit_id);
            idle_quit_id = Timeout.add_seconds (5, () => {
                idle_quit_id = 0;
                if (!cfg.desktop_on () && !store.any_enabled () && !engine.busy ()) quit ();
                return Source.REMOVE;
            });
        }

        /* ---- desktop clock ---- */

        private void refresh_desktop () {
            ticker.seconds = cfg.desktop_on () && cfg.show_seconds;
            restyle ();
            sync_windows ();
            update_text ();
            queue_idle_check ();
        }

        private void queue_sync () {
            /* monitor details arrive in several steps on Wayland */
            Timers.cancel (ref sync_id);
            sync_id = Timeout.add (500, () => {
                sync_id = 0;
                sync_windows ();
                update_text ();
                return Source.REMOVE;
            });
        }

        /* One window per connected, enabled monitor, positioned and sized */
        private void sync_windows () {
            var connected = new HashTable<string, Gdk.Monitor> (str_hash, str_equal);
            bool new_monitor = false;
            if (cfg.desktop_on () && GtkLayerShell.is_supported ()) {
                var scanned = Monitors.scan (Gdk.Display.get_default ());
                foreach (var e in scanned.data) {
                    connected.insert (e.id, e.monitor);
                    if (!cfg.monitors.contains (e.id)) new_monitor = true;
                }
            }

            windows.foreach_remove ((id, w) => {
                var m = connected.lookup (id);
                if (m == null || m != w.monitor || !cfg.get_monitor (id).enabled) {
                    w.destroy ();
                    return true;
                }
                return false;
            });

            connected.foreach ((id, m) => {
                var mc = cfg.get_monitor (id);
                if (!mc.enabled) return;
                var w = windows.lookup (id);
                if (w == null) {
                    w = new ClockWindow (m, id);
                    windows.insert (id, w);
                }
                w.apply (cfg, mc);
                w.show ();
            });
            if (new_monitor) cfg.queue_save ();
        }

        private void restyle () {
            var shadow = cfg.shadow ? "text-shadow: 1px 2px 4px rgba(0,0,0,0.65);" : "";
            var data = """
                window.ext-clock { background-color: transparent; }
                window.ext-clock label { color: %s; %s }
                window.ext-clock label.ec-time { color: %s; }
            """.printf (cfg.date_color, shadow, cfg.time_color);
            try {
                css.load_from_data (data);
            } catch (Error e) {
                warning ("bad colour: %s", e.message);
            }
        }

        private void update_text () {
            if (windows.size () == 0) return;
            var now = new DateTime.now_local ();
            var time = Fmt.time (now, cfg.use_24h, cfg.show_seconds);
            string? date = cfg.show_date ? cfg.date_text (now) : null;
            var d = SunDay.for_day (now, cfg.latitude, cfg.longitude, cfg.twilight);
            windows.foreach ((id, w) => w.update (time, date, cfg, d));
        }
    }

    public static int main (string[] args) {
        Intl.setlocale ();
        I18n.init ();
        Environment.set_prgname (APP_ID);
        Environment.set_application_name ("Extended Clock");
        Gst.init (ref args);
        return new App ().run (args);
    }
}
