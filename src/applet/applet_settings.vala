// SPDX-License-Identifier: GPL-2.0-or-later

/* The applet's page in Budgie Desktop Settings → Panel.
 *
 *   Clock options, as in Budgie's own clock applet
 *   Location: Latitude, Longitude
 *   Menu
 *     [✓] Calendar          ▸  ↑ ↓
 *     [✓] Sun graph         ▾  ↑ ↓
 *          Hours shown
 *     ...
 *
 * Each menu section folds its own options away; they grey out while the
 * section is off. Location is shared with the desktop clock; what the menu
 * shows of the sun is the menu's own. */

namespace ExtendedClock {

    public class AppletSettings : Gtk.Box {
        private Config cfg;

        public AppletSettings () {
            Object (orientation: Gtk.Orientation.VERTICAL, spacing: 0);
            cfg = Config.get_default ();
            var g = new PrefsGrid (cfg);
            g.margin = 0;
            add (g);

            /* as in Budgie's clock applet */
            var date = g.switch_row (_("Show date"), "panel-show-date");
            var secs = g.switch_row (_("Show seconds"), "panel-show-seconds");
            var h24 = g.switch_row (_("Use 24 hour time"), "use-24h");
            g.switch_row (_("Custom Format"), "panel-use-custom-format");
            var fmt = g.wide_entry ("panel-format", /* xgettext:no-c-format */ _("strftime codes, e.g. %H:%M  %a %-d %b"));
            g.switch_row (_("Custom Timezone"), "panel-use-custom-timezone");
            var tz = timezone_box ();
            g.wide (tz);
            g.switch_row (_("Bell icon for alarms"), "panel-show-bell");

            foreach (var w in new Gtk.Widget[] { date, secs, h24 })
                cfg.bind_property ("panel-use-custom-format", w, "sensitive",
                                   BindingFlags.SYNC_CREATE | BindingFlags.INVERT_BOOLEAN);
            cfg.bind_property ("panel-use-custom-format", fmt, "sensitive", BindingFlags.SYNC_CREATE);
            cfg.bind_property ("panel-use-custom-timezone", tz, "sensitive", BindingFlags.SYNC_CREATE);

            /* always visible: the applet may be installed without the Raven widget */
            var place = new Gtk.Label (_("Location"));
            place.xalign = 0;
            place.margin_top = 8;
            g.wide (place);
            g.location_rows ();

            var title = new Gtk.Label (_("Dropdown menu"));
            title.xalign = 0;
            title.margin_top = 8;
            g.wide (title);
            g.wide (new SectionsEditor (cfg));

            show_all ();
        }

        /* Same zone box as the world clocks. A city or zone is taken on
         * Enter, on picking from the list, or on leaving the box; the box
         * then shows the zone id, with its offset from local time below. */
        private Gtk.Box timezone_box () {
            var box = new Gtk.Box (Gtk.Orientation.VERTICAL, 2);
            var entry = new ZoneEntry ();
            var offset = Ui.dim_label (null);
            offset.xalign = 0;
            box.pack_start (entry, false, false, 0);
            box.pack_start (offset, false, false, 0);

            Ui.Func show = () => {
                if (!entry.has_focus) entry.text = cfg.panel_timezone;
                var c = new WorldClock (cfg.panel_timezone.strip (), "");
                if (c.time_zone () == null) {
                    offset.label = _("Unknown zone, showing UTC");
                    return;
                }
                var now = new DateTime.now_local ();
                /* Translators: %s is an offset: "+6h from local time" */
                offset.label = c.offset_seconds (now) == 0 ? _("Same as local time")
                                                           : _("%s from local time").printf (c.offset_text (now));
            };
            Ui.Func commit = () => {
                if (entry.text.strip () == cfg.panel_timezone) return;
                var z = entry.resolve ();
                if (z == null) return;
                cfg.panel_timezone = z;
                entry.text = z;
                entry.set_position (-1);
            };
            entry.activate.connect (() => commit ());
            entry.picked.connect (() => commit ());
            /* a value that doesn't resolve stays, marked red, rather than vanishing */
            entry.focus_out_event.connect (() => { commit (); return false; });
            Ui.tie (this, cfg, cfg.notify["panel-timezone"].connect (() => show ()));
            show ();
            return box;
        }
    }

    /* Ordered, tickable list of menu sections, kept in Config.popover_sections,
     * each with its options folded underneath */
    public class SectionsEditor : Gtk.Box {
        private Config cfg;
        private string built_for = "";
        private GenericSet<string> open_ids = new GenericSet<string> (str_hash, str_equal);

        public SectionsEditor (Config cfg) {
            Object (orientation: Gtk.Orientation.VERTICAL, spacing: 0);
            this.cfg = cfg;
            get_style_context ().add_class ("frame");
            rebuild ();
            Ui.tie (this, cfg, cfg.changed.connect (() => { if (cfg.popover_sections != built_for) rebuild (); }));
        }

        private void store (Section[] list) {
            built_for = Section.join (list);
            cfg.popover_sections = built_for;
        }

        private void rebuild () {
            foreach (var c in get_children ()) c.destroy ();
            built_for = cfg.popover_sections;
            var list = Section.parse (built_for);
            for (int i = 0; i < list.length; i++) {
                if (i > 0) pack_start (new Gtk.Separator (Gtk.Orientation.HORIZONTAL), false, false, 0);
                pack_start (section_row (list, i), false, false, 0);
            }
            show_all ();
        }

        private Gtk.Widget section_row (Section[] list, int idx) {
            var id = list[idx].id;
            var outer = new Gtk.Box (Gtk.Orientation.VERTICAL, 0);

            var head = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 2);
            head.margin_start = 6;
            head.margin_end = 2;
            var check = new Gtk.CheckButton.with_label (Section.title (id));
            check.active = list[idx].shown;
            check.toggled.connect (() => {
                var l = Section.parse (cfg.popover_sections);
                l[idx].shown = check.active;
                store (l);
            });
            head.pack_start (check, true, true, 0);

            var options = options_for (id);
            var revealer = new Gtk.Revealer ();
            revealer.transition_duration = 150;
            if (options != null) {
                var more = new Gtk.ToggleButton ();
                more.relief = Gtk.ReliefStyle.NONE;
                more.tooltip_text = _("Options");
                more.active = open_ids.contains (id);
                var arrow = new Gtk.Image.from_icon_name (Ui.fold_icon (more.active), Gtk.IconSize.MENU);
                more.add (arrow);
                revealer.reveal_child = more.active;
                more.toggled.connect (() => {
                    revealer.reveal_child = more.active;
                    arrow.icon_name = Ui.fold_icon (more.active);
                    if (more.active) open_ids.add (id); else open_ids.remove (id);
                });
                head.pack_start (more, false, false, 0);

                options.margin_start = 30;
                options.margin_end = 8;
                options.margin_bottom = 8;
                check.bind_property ("active", options, "sensitive", BindingFlags.SYNC_CREATE);
                revealer.add (options);
            }

            var up = Ui.flat_icon_button ("go-up-symbolic", _("Move up"));
            var down = Ui.flat_icon_button ("go-down-symbolic", _("Move down"));
            up.sensitive = idx > 0;
            down.sensitive = idx < list.length - 1;
            up.clicked.connect (() => move (idx, -1));
            down.clicked.connect (() => move (idx, 1));
            head.pack_start (up, false, false, 0);
            head.pack_start (down, false, false, 0);

            outer.pack_start (head, false, false, 0);
            outer.pack_start (revealer, false, false, 0);
            return outer;
        }

        private void move (int idx, int by) {
            var l = Section.parse (cfg.popover_sections);
            int j = idx + by;
            if (j < 0 || j >= l.length) return;
            var tmp = l[idx];
            l[idx] = l[j];
            l[j] = tmp;
            store (l);
            rebuild ();
        }

        /* ---- each section's options ---- */

        private PrefsGrid small_grid () {
            var g = new PrefsGrid (cfg);
            g.margin = 0;
            g.row_spacing = 6;
            return g;
        }

        private Gtk.Widget? options_for (string id) {
            switch (id) {
            case "calendar": return calendar_options ();
            case "sungraph": return graph_options ();
            case "sun":      return sun_options ();
            case "clocks":   return new ZoneEditor (cfg);
            case "alarms":   return alarm_options ();
            default:         return null;
            }
        }

        private Gtk.Widget calendar_options () {
            var g = small_grid ();
            g.int_choice_row (_("Week starts on"), "week-start", { 1, 7 }, { _("Monday"), _("Sunday") });
            return g;
        }

        private Gtk.Widget graph_options () {
            var g = small_grid ();
            g.graph_hours_row ("graph-hours");
            return g;
        }

        private Gtk.Widget sun_options () {
            var g = small_grid ();
            g.twilight_row (_("Dawn / dusk"), "menu-twilight");
            g.switch_row (_("Golden hour"), "menu-golden-hour");
            g.switch_row (_("Day length"), "menu-day-length");
            return g;
        }

        private Gtk.Widget alarm_options () {
            var g = small_grid ();
            g.row (_("Alarm sound"), sound_chooser ("alarm-sound", false));
            g.row (_("Timer sound"), sound_chooser ("timer-sound", true));
            g.spin_row (_("Fade in (s)"), "fade-in-seconds", 0, 300, 5, 0,
                        _("Seconds to reach full volume; 0 = full volume straight away"));
            g.switch_row (_("Pause media"), "pause-media");
            g.spin_row (_("Snooze (min)"), "snooze-minutes", 1, 120, 1);
            g.spin_row (_("Stop after (min)"), "ring-minutes", 1, 120, 1, 0, _("Stop ringing by itself after this long"));
            return g;
        }

        private const string OTHER = "\x01other";

        /* A system sound from /usr/share/sounds, or any file; ▶ plays it */
        private Gtk.Widget sound_chooser (string prop, bool timer) {
            var box = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 0);
            box.get_style_context ().add_class (Gtk.STYLE_CLASS_LINKED);
            var combo = new Gtk.ComboBoxText ();
            combo.width_request = 150;

            bool filling = false;
            Ui.Func refill = () => {
                string current;
                cfg.get (prop, out current);
                filling = true;
                combo.remove_all ();
                var def = Sounds.default_sound (timer);
                combo.append ("", def != null ? _("Default (%s)").printf (Sounds.title_for (def)) : _("Default"));
                bool listed = current == "";
                foreach (var path in Sounds.list ()) {
                    combo.append (path, Sounds.title_for (path));
                    if (path == current) listed = true;
                }
                if (!listed) combo.append (current, Path.get_basename (current));
                combo.append (OTHER, _("Other file…"));
                combo.active_id = current;
                filling = false;
            };
            refill ();

            combo.changed.connect (() => {
                if (filling || combo.active_id == null) return;
                if (combo.active_id != OTHER) {
                    cfg.set (prop, combo.active_id);
                    return;
                }
                var dlg = new Gtk.FileChooserNative (timer ? _("Timer sound") : _("Alarm sound"),
                                                     (Gtk.Window) get_toplevel (),
                                                     Gtk.FileChooserAction.OPEN, _("_Use"), _("_Cancel"));
                var filter = new Gtk.FileFilter ();
                filter.set_filter_name (_("Audio"));
                filter.add_mime_type ("audio/*");
                dlg.add_filter (filter);
                if (dlg.run () == Gtk.ResponseType.ACCEPT) cfg.set (prop, dlg.get_filename () ?? "");
                refill ();
            });

            var test = new Gtk.Button.from_icon_name ("media-playback-start-symbolic", Gtk.IconSize.MENU);
            test.tooltip_text = _("Play it");
            test.clicked.connect (() => {
                string current;
                cfg.get (prop, out current);
                AlarmClient.get_default ().test_sound (Sounds.resolve (current, timer) ?? "");
            });

            box.pack_start (combo, true, true, 0);
            box.pack_start (test, false, false, 0);
            return box;
        }
    }

    /* World clock list: each zone with its name and a remove button, then a
     * line to add one (the zone box completes from the system's zones). */
    public class ZoneEditor : Gtk.Box {
        private Config cfg;
        private Gtk.Box rows;
        private string built_for = "\x01";

        public ZoneEditor (Config cfg) {
            Object (orientation: Gtk.Orientation.VERTICAL, spacing: 6);
            this.cfg = cfg;

            rows = new Gtk.Box (Gtk.Orientation.VERTICAL, 2);
            pack_start (rows, false, false, 0);

            var add_line = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 0);
            add_line.get_style_context ().add_class (Gtk.STYLE_CLASS_LINKED);
            var zone = new ZoneEntry ();
            var name = new Gtk.Entry ();
            name.placeholder_text = _("Name");
            name.width_chars = 8;
            var add = new Gtk.Button.from_icon_name ("list-add-symbolic", Gtk.IconSize.MENU);
            add.tooltip_text = _("Add this clock");
            Ui.Func do_add = () => {
                var z = zone.resolve ();
                if (z == null) return;
                var list = WorldClock.parse (cfg.world_clocks);
                /* a city name typed by hand doubles as the clock's name */
                var label = name.text.strip ();
                list += new WorldClock (z, label);
                cfg.world_clocks = WorldClock.join (list);
                zone.text = "";
                name.text = "";
            };
            zone.activate.connect (() => do_add ());
            name.activate.connect (() => do_add ());
            add.clicked.connect (() => do_add ());
            add_line.pack_start (zone, true, true, 0);
            add_line.pack_start (name, false, false, 0);
            add_line.pack_start (add, false, false, 0);
            pack_start (add_line, false, false, 0);

            rebuild ();
            Ui.tie (this, cfg, cfg.changed.connect (rebuild));
        }

        private void rebuild () {
            if (cfg.world_clocks == built_for) return;
            built_for = cfg.world_clocks;
            foreach (var c in rows.get_children ()) c.destroy ();
            var list = WorldClock.parse (built_for);
            if (list.length == 0) {
                var l = Ui.dim_label (_("No clocks yet"));
                l.xalign = 0;
                rows.pack_start (l, false, false, 0);
            }
            for (int i = 0; i < list.length; i++) {
                int idx = i;
                var line = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 6);
                var l = new Gtk.Label (null);
                l.set_markup ("%s  <span alpha=\"55%%\">%s</span>".printf (
                    Markup.escape_text (list[i].name), Markup.escape_text (list[i].zone)));
                l.xalign = 0;
                l.ellipsize = Pango.EllipsizeMode.END;
                var rm = Ui.flat_icon_button ("list-remove-symbolic", _("Remove"));
                rm.clicked.connect (() => {
                    var cur = WorldClock.parse (cfg.world_clocks);
                    WorldClock[] keep = {};
                    for (int j = 0; j < cur.length; j++) if (j != idx) keep += cur[j];
                    cfg.world_clocks = WorldClock.join (keep);
                });
                line.pack_start (l, true, true, 0);
                line.pack_start (rm, false, false, 0);
                rows.pack_start (line, false, false, 0);
            }
            rows.show_all ();
        }
    }
}
