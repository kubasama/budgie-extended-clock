// SPDX-License-Identifier: GPL-2.0-or-later

/* The Raven widget. It shows today's sun times and switches the desktop
 * clock: adding the widget turns it on, removing it turns it off. The clock
 * itself is drawn by the background service. */

namespace ExtendedClock {

    public class RavenPluginImpl : Peas.ExtensionBase, Budgie.RavenPlugin {
        public Budgie.RavenWidget new_widget_instance (string uuid, GLib.Settings? settings) {
            return new ClockWidget (uuid, settings);
        }

        public bool supports_settings () {
            return true;
        }
    }

    public class ClockWidget : Budgie.RavenWidget {
        private const string RAVEN_SCHEMA = "org.buddiesofbudgie.budgie-desktop.raven.widgets";

        private Config cfg;
        private string uuid;
        private Gtk.Revealer revealer;
        private SunRows rows;
        private Gtk.Label place_hint;
        private Gtk.Label day_label;
        private bool was_parented = false;

        public ClockWidget (string uuid, GLib.Settings? settings) {
            initialize (uuid, settings);
            this.uuid = uuid;
            cfg = Config.get_default ();

            var main_box = new Gtk.Box (Gtk.Orientation.VERTICAL, 0);
            add (main_box);

            var header = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 0);
            header.get_style_context ().add_class ("raven-header");
            main_box.add (header);
            var icon = new Gtk.Image.from_icon_name ("budgie-extended-clock-symbolic", Gtk.IconSize.MENU);
            icon.margin = 4;
            icon.margin_start = 12;
            icon.margin_end = 10;
            header.add (icon);
            header.add (new Gtk.Label ("Extended Clock"));

            bool expanded = settings != null ? settings.get_boolean ("expanded") : true;
            var expander = new Gtk.Button.from_icon_name (Ui.fold_icon (expanded), Gtk.IconSize.MENU);
            expander.get_style_context ().add_class ("flat");
            expander.get_style_context ().add_class ("expander-button");
            expander.margin = 4;
            expander.valign = Gtk.Align.CENTER;
            header.pack_end (expander, false, false, 0);

            var content = new Gtk.Box (Gtk.Orientation.VERTICAL, 6);
            content.get_style_context ().add_class ("raven-background");
            revealer = new Gtk.Revealer ();
            revealer.add (content);
            revealer.reveal_child = expanded;
            main_box.add (revealer);

            expander.clicked.connect (() => {
                revealer.reveal_child = !revealer.child_revealed;
                if (settings != null) settings.set_boolean ("expanded", revealer.reveal_child);
                var img = (Gtk.Image?) expander.get_image ();
                img.set_from_icon_name (Ui.fold_icon (revealer.reveal_child), Gtk.IconSize.MENU);
            });

            var inner = new Gtk.Box (Gtk.Orientation.VERTICAL, 4);
            inner.margin_start = inner.margin_end = 12;
            inner.margin_top = inner.margin_bottom = 8;
            content.add (inner);

            day_label = Ui.dim_label (null);
            day_label.xalign = 0;
            inner.add (day_label);

            rows = new SunRows ();
            rows.halign = Gtk.Align.START;
            double pt = Layout.points (get_pango_context ().get_font_description (), 10.0);
            rows.apply_style (Layout.attrs (null), Layout.icon_px (pt) + 2, false, Gtk.Align.START);
            inner.add (rows);

            place_hint = Ui.placeholder ("Set your location in Budgie Desktop Settings → Raven → Widgets → Extended Clock → Sun.", 0);
            place_hint.xalign = 0;
            place_hint.max_width_chars = 30;
            inner.add (place_hint);

            show_all ();
            refresh ();

            /* methods rather than lambdas, so they disconnect with the widget */
            cfg.changed.connect (refresh);
            raven_expanded.connect (on_expanded);
            parent_set.connect (on_parent_set);

            Idle.add (() => {
                cfg.desktop_enabled = true;
                Service.ensure_running ();
                return Source.REMOVE;
            });
        }

        private void on_expanded (bool expanded) { if (expanded) refresh (); }

        private void refresh () {
            var now = new DateTime.now_local ();
            bool has_place = cfg.has_location ();
            day_label.label = now.format (Config.DEFAULT_DATE_FORMAT) ?? "";
            place_hint.visible = !has_place;
            rows.visible = has_place;
            if (has_place)
                rows.update (cfg, SunDay.for_day (now, cfg.latitude, cfg.longitude, cfg.twilight), true);
        }

        /* Raven unparents widgets both when one is removed and when the panel
         * exits. Only a removal drops the uuid from Raven's list, so check
         * that before stopping the clock. */
        private void on_parent_set (Gtk.Widget? previous) {
            if (get_parent () != null) { was_parented = true; return; }
            if (was_parented) stop_if_removed (uuid);
        }

        private static void stop_if_removed (string uuid) {
            Timeout.add (700, () => {
                var src = SettingsSchemaSource.get_default ();
                if (src == null || src.lookup (RAVEN_SCHEMA, true) == null) return Source.REMOVE;
                var s = new GLib.Settings (RAVEN_SCHEMA);
                foreach (var u in s.get_strv ("uuids")) if (u == uuid) return Source.REMOVE;
                /* the service notices, hides the clock, and quits if it has no alarms */
                var cfg = Config.get_default ();
                cfg.desktop_enabled = false;
                cfg.save ();
                return Source.REMOVE;
            });
        }

        public override Gtk.Widget build_settings_ui () {
            return new SettingsPages ();
        }
    }
}

[ModuleInit]
public void peas_register_types (TypeModule module) {
    var objmodule = module as Peas.ObjectModule;
    objmodule.register_extension_type (typeof (Budgie.RavenPlugin), typeof (ExtendedClock.RavenPluginImpl));
}
