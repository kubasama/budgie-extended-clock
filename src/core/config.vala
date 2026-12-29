// SPDX-License-Identifier: GPL-2.0-or-later

/* Settings, in ~/.config/budgie-extended-clock/config.ini.
 *
 * Every setting is a GObject property. The INI group comes from the
 * property's nick and the key from its name, so load and save are generic
 * (see keyfile.vala) and settings pages bind widgets straight to them. */

namespace ExtendedClock {

    public enum Anchor {
        TOP_LEFT, TOP, TOP_RIGHT,
        LEFT, CENTER, RIGHT,
        BOTTOM_LEFT, BOTTOM, BOTTOM_RIGHT;

        /* "top-left", "center", ... (the enum nicks, also used in the INI) */
        public string to_name () { return KeyFileIO.nick (typeof (Anchor), this); }

        public static Anchor from_cell (int col, int row) {
            return (Anchor) (row.clamp (0, 2) * 3 + col.clamp (0, 2));
        }

        public int col () { return ((int) this) % 3; }
        public int row () { return ((int) this) / 3; }

        public bool is_left ()   { return col () == 0; }
        public bool is_right ()  { return col () == 2; }
        public bool is_top ()    { return row () == 0; }
        public bool is_bottom () { return row () == 2; }
        /* whether offset_x / offset_y mean anything for this anchor */
        public bool has_x ()     { return col () != 1; }
        public bool has_y ()     { return row () != 1; }
    }

    public class MonitorConfig : Object {
        public bool enabled { get; set; default = true; }
        public Anchor position { get; set; default = Anchor.TOP_RIGHT; }

        private int _offset_x = 48;
        private int _offset_y = 48;
        private int _scale = 100;
        /* px from the left/right edge */
        public int offset_x { get { return _offset_x; } set { _offset_x = value.clamp (0, 10000); } }
        /* px from the top/bottom edge */
        public int offset_y { get { return _offset_y; } set { _offset_y = value.clamp (0, 10000); } }
        /* text size, % */
        public int scale    { get { return _scale; }    set { _scale = value.clamp (25, 500); } }

        public void copy_position_from (MonitorConfig o) {
            position = o.position; offset_x = o.offset_x; offset_y = o.offset_y; scale = o.scale;
        }
    }

    public class Config : SyncedFile {
        public const string DEFAULT_DATE_FORMAT = "%A, %-d %B";
        public const string DEFAULT_SECTIONS = "calendar,sungraph,sun,clocks,alarms";
        public const string DEFAULT_PANEL_FORMAT = "%H:%M:%S %d.%m.%Y";

        /* shared by the desktop clock, the panel clock and the sun rows */
        [Description (nick = "clock")] public bool use_24h { get; set; default = true; }
        [Description (nick = "clock")] public bool show_seconds { get; set; default = false; }
        [Description (nick = "clock")] public bool show_date { get; set; default = true; }
        [Description (nick = "clock")] public string date_format { get; set; default = DEFAULT_DATE_FORMAT; }

        [Description (nick = "sun")] public bool show_sun { get; set; default = false; }
        [Description (nick = "sun")] public double latitude { get; set; default = 0.0; }
        [Description (nick = "sun")] public double longitude { get; set; default = 0.0; }
        [Description (nick = "sun")] public Twilight twilight { get; set; default = Twilight.NONE; }
        [Description (nick = "sun")] public bool show_golden_hour { get; set; default = false; }
        [Description (nick = "sun")] public bool show_day_length { get; set; default = false; }

        /* on while the Raven widget is added; set by the widget, not the user */
        [Description (nick = "desktop")] public bool desktop_enabled { get; set; default = false; }
        /* the user's choice, kept when the widget is removed (see desktop_on ()) */
        [Description (nick = "desktop")] public bool show_on_desktop { get; set; default = true; }

        /* the widget's card in Raven */
        [Description (nick = "raven")] public bool show_in_raven { get; set; default = true; }
        [Description (nick = "raven")] public bool raven_show_graph { get; set; default = true; }
        /* hours across its sun graph */
        [Description (nick = "raven")] public int raven_graph_hours { get; set; default = 24; }

        [Description (nick = "style")] public string time_font { get; set; default = "Sans Light 56"; }
        [Description (nick = "style")] public string date_font { get; set; default = "Sans 18"; }
        [Description (nick = "style")] public string time_color { get; set; default = "rgba(255,255,255,0.95)"; }
        [Description (nick = "style")] public string date_color { get; set; default = "rgba(255,255,255,0.90)"; }
        [Description (nick = "style")] public bool shadow { get; set; default = true; }

        [Description (nick = "monitors")] public bool show_on_new_monitors { get; set; default = true; }

        /* the panel clock, same options as Budgie's own clock applet */
        [Description (nick = "panel")] public bool panel_show_date { get; set; default = false; }
        [Description (nick = "panel")] public bool panel_show_seconds { get; set; default = false; }
        [Description (nick = "panel")] public bool panel_use_custom_format { get; set; default = false; }
        [Description (nick = "panel")] public string panel_format { get; set; default = DEFAULT_PANEL_FORMAT; }
        [Description (nick = "panel")] public bool panel_use_custom_timezone { get; set; default = false; }
        [Description (nick = "panel")] public string panel_timezone { get; set; default = "UTC"; }
        [Description (nick = "panel")] public bool panel_show_bell { get; set; default = true; }
        [Description (nick = "panel")] public bool alarms_expanded { get; set; default = true; }

        /* the menu (the applet's popover): its own choice of sun rows, so
         * it can be detailed while the desktop stays simple, or the other
         * way round. Location is shared. */
        [Description (nick = "menu")] public Twilight menu_twilight { get; set; default = Twilight.NONE; }
        [Description (nick = "menu")] public bool menu_golden_hour { get; set; default = false; }
        [Description (nick = "menu")] public bool menu_day_length { get; set; default = true; }
        /* hours across the sun graph */
        [Description (nick = "menu")] public int graph_hours { get; set; default = 24; }
        /* 1 = Monday … 7 = Sunday */
        [Description (nick = "menu")] public int week_start { get; set; default = 1; }
        /* "Europe/London|London;Asia/Tokyo|Tokyo" (see WorldClock) */
        [Description (nick = "menu")] public string world_clocks { get; set; default = ""; }
        /* popover sections in order; "!" in front hides one */
        [Description (nick = "panel")] public string popover_sections { get; set; default = DEFAULT_SECTIONS; }

        /* empty = the system's alarm sound (see Sounds.default_sound) */
        [Description (nick = "alarms")] public string alarm_sound { get; set; default = ""; }
        /* empty = the system's "complete" sound */
        [Description (nick = "alarms")] public string timer_sound { get; set; default = ""; }
        /* seconds to ramp the volume up; 0 = full volume at once */
        [Description (nick = "alarms")] public int fade_in_seconds { get; set; default = 30; }
        [Description (nick = "alarms")] public bool pause_media { get; set; default = true; }
        [Description (nick = "alarms")] public int snooze_minutes { get; set; default = 10; }
        /* stop ringing by itself after this long */
        [Description (nick = "alarms")] public int ring_minutes { get; set; default = 10; }

        /* per-monitor desktop clock settings, "[monitor:<id>]" in the INI */
        public HashTable<string, MonitorConfig> monitors =
            new HashTable<string, MonitorConfig> (str_hash, str_equal);

        private const string MONITOR_PREFIX = "monitor:";
        private static Config? instance = null;

        public static Config get_default () {
            if (instance == null) instance = new Config ();
            return instance;
        }

        private Settings? interface_settings = null;

        private Config () {
            setup ("config.ini");
            if (panel_format.strip () == "") panel_format = DEFAULT_PANEL_FORMAT;   /* 2.0 saved it empty */
            follow_system_clock_format ();
        }

        /* 12/24-hour comes from the system setting, like Budgie's own clock;
         * switching it here switches it there too */
        private void follow_system_clock_format () {
            const string SCHEMA = "org.gnome.desktop.interface";
            var src = SettingsSchemaSource.get_default ();
            var schema = src != null ? src.lookup (SCHEMA, true) : null;
            if (schema == null || !schema.has_key ("clock-format")) return;
            interface_settings = new Settings (SCHEMA);
            interface_settings.bind_with_mapping ("clock-format", this, "use-24h", SettingsBindFlags.DEFAULT,
                (value, variant) => { value.set_boolean (variant.get_string () == "24h"); return true; },
                (value, type) => new Variant.string (value.get_boolean () ? "24h" : "12h"),
                null, null);
        }

        /* the panel clock's time zone */
        public TimeZone panel_time_zone () {
            if (!panel_use_custom_timezone) return new TimeZone.local ();
            try {
                return new TimeZone.identifier (panel_timezone.strip ());
            } catch (Error e) {
                return new TimeZone.utc ();
            }
        }

        /* Whether to draw the desktop clock. The plugin file check matters when
         * the widget is its own package: removing that package can't clear
         * desktop_enabled, and the clock would stay with no settings page. */
        public bool desktop_on () {
            return desktop_enabled && show_on_desktop && FileUtils.test (RAVEN_PLUGIN_FILE, FileTest.EXISTS);
        }

        /* the desktop clock's date; the untouched default follows the language */
        public string date_text (DateTime t) {
            if (date_format == DEFAULT_DATE_FORMAT) return Fmt.long_date (t);
            return (t.format (date_format) ?? "").strip ();
        }

        public bool has_location () { return latitude != 0.0 || longitude != 0.0; }

        public bool has_world_clocks () { return WorldClock.parse (world_clocks).length > 0; }

        private MonitorConfig add_monitor (string id) {
            var mc = new MonitorConfig ();
            mc.enabled = show_on_new_monitors;
            mc.notify.connect (edited);
            monitors.insert (id, mc);
            return mc;
        }

        /* Settings for a monitor, created (from the defaults) on first use */
        public MonitorConfig get_monitor (string id) {
            return monitors.lookup (id) ?? add_monitor (id);
        }

        protected override void read (KeyFile kf) {
            KeyFileIO.read (kf, null, this);
            read_groups<MonitorConfig> (kf, MONITOR_PREFIX, monitors, add_monitor);
        }

        protected override void write (KeyFile kf) {
            KeyFileIO.write (kf, null, this);
            write_groups<MonitorConfig> (kf, MONITOR_PREFIX, monitors);
        }
    }

    /* The popover's sections: "calendar,!sun,alarms" = calendar and alarms
     * shown, sun hidden, in that order. Unknown ids are dropped and missing
     * ones added at the end, switched on. */
    public struct Section {
        public string id;
        public bool shown;

        public const string[] ALL = { "calendar", "sungraph", "sun", "clocks", "alarms" };

        public static string title (string id) {
            switch (id) {
            case "calendar": return _("Calendar");
            case "sun":      return _("Sun times");
            case "sungraph": return _("Sun graph");
            case "clocks":   return _("World clocks");
            case "alarms":   return _("Alarms and timers");
            default:         return id;
            }
        }

        public static Section[] parse (string s) {
            Section[] list = {};
            var seen = new GenericSet<string> (str_hash, str_equal);
            foreach (var part in s.split (",")) {
                var p = part.strip ();
                bool shown = !p.has_prefix ("!");
                if (!shown) p = p.substring (1).strip ();
                if (!(p in ALL) || seen.contains (p)) continue;
                seen.add (p);
                list += Section () { id = p, shown = shown };
            }
            /* sections added in a later version show up switched on */
            foreach (var id in ALL) if (!seen.contains (id)) list += Section () { id = id, shown = true };
            return list;
        }

        public static string join (Section[] list) {
            string[] parts = {};
            foreach (var sec in list) parts += (sec.shown ? "" : "!") + sec.id;
            return string.joinv (",", parts);
        }
    }
}
