// SPDX-License-Identifier: GPL-2.0-or-later

/* The Raven widget: a card in Raven with the sun graph and today's sun times,
 * and the clock on the desktop. Either can be switched off in its settings
 * (show-in-raven, show-on-desktop). The desktop clock lives as long as the
 * widget is added; it is drawn by the background service. */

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
        private Gtk.Box card;
        private SunGraph graph;
        private SunRows rows;
        private Gtk.Label place_hint;
        private Gtk.Label day_label;
        private bool was_parented = false;
        private bool desktop_was_on = false;

        public ClockWidget (string uuid, GLib.Settings? settings) {
            initialize (uuid, settings);
            this.uuid = uuid;
            cfg = Config.get_default ();

            card = new Gtk.Box (Gtk.Orientation.VERTICAL, 0);
            add (card);

            var header = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 0);
            header.get_style_context ().add_class ("raven-header");
            card.add (header);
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
            card.add (revealer);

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

            var no_place = _("Set your location in Budgie Desktop Settings → Raven → Widgets → Extended Clock.");
            graph = new SunGraph ("raven-graph-hours", no_place);
            graph.margin_top = 4;
            graph.margin_bottom = 2;
            inner.add (graph);

            rows = new SunRows ();
            rows.halign = Gtk.Align.START;
            double pt = Layout.points (get_pango_context ().get_font_description (), 10.0);
            rows.apply_style (Layout.attrs (null), Layout.icon_px (pt) + 2, false, Gtk.Align.START);
            inner.add (rows);

            place_hint = Ui.placeholder (no_place, 0);
            place_hint.xalign = 0;
            place_hint.max_width_chars = 30;
            inner.add (place_hint);

            /* from here on refresh () decides what is visible; Raven calls
             * show_all () on everything in it each time it opens */
            card.show_all ();
            foreach (var w in new Gtk.Widget[] { this, graph, rows, place_hint }) w.no_show_all = true;
            refresh ();

            /* methods rather than lambdas, so they disconnect with the widget */
            cfg.changed.connect (on_cfg_changed);
            raven_expanded.connect (on_expanded);
            parent_set.connect (on_parent_set);

            Idle.add (() => {
                cfg.desktop_enabled = true;
                follow_desktop ();
                return Source.REMOVE;
            });
        }

        private void on_cfg_changed () {
            refresh ();
            follow_desktop ();
        }

        /* The service quits while there's nothing to draw or ring, so start it
         * when the desktop clock comes on. Switching off it notices itself. */
        private void follow_desktop () {
            bool on = cfg.desktop_on ();
            if (on && !desktop_was_on) Service.ensure_running ();
            desktop_was_on = on;
        }

        private void on_expanded (bool expanded) { if (expanded) refresh (); }

        private void refresh () {
            var now = new DateTime.now_local ();
            bool has_place = cfg.has_location ();
            visible = cfg.show_in_raven;
            day_label.label = Fmt.long_date (now);
            graph.visible = has_place && cfg.raven_show_graph;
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

/* data/ExtendedClockRaven.plugin.in's Description, listed here because xgettext
 * can't read .plugin files. Keep the two the same or the translation is lost. */
public const string EXTENDED_CLOCK_RAVEN_DESCRIPTION = N_("Sun times and a sun graph in Raven, and a clock on your desktop");

[ModuleInit]
public void peas_register_types (TypeModule module) {
    var objmodule = module as Peas.ObjectModule;
    ExtendedClock.I18n.init ();
    objmodule.register_extension_type (typeof (Budgie.RavenPlugin), typeof (ExtendedClock.RavenPluginImpl));
}
