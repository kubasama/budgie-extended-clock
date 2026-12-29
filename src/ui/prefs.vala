// SPDX-License-Identifier: GPL-2.0-or-later

/* A settings grid whose controls are bound both ways to properties of one
 * object (usually Config), so changes apply live and edits from the other
 * process show up by themselves. Used by the Raven widget and the applet.
 * With no target it is just the label | control layout (the alarm forms). */

namespace ExtendedClock {

    public class PrefsGrid : Gtk.Grid {
        public const BindingFlags BOTH = BindingFlags.BIDIRECTIONAL | BindingFlags.SYNC_CREATE;

        private Object? target;
        private int r = 0;

        public PrefsGrid (Object? target) {
            this.target = target;
            row_spacing = 6;
            column_spacing = 12;
            margin = 6;
        }

        public static Gtk.Label text (string s, bool dim = false) {
            var l = new Gtk.Label (s);
            l.xalign = 0;
            l.wrap = true;
            l.max_width_chars = 40;
            if (dim) l.get_style_context ().add_class ("dim-label");
            return l;
        }

        public static Gtk.Widget scrolled (Gtk.Widget child) {
            var sc = new Gtk.ScrolledWindow (null, null);
            sc.hscrollbar_policy = Gtk.PolicyType.NEVER;
            sc.propagate_natural_height = true;
            sc.max_content_height = 520;
            sc.add (child);
            return sc;
        }

        public void section (string title) {
            var l = new Gtk.Label (null);
            l.set_markup ("<b>%s</b>".printf (Markup.escape_text (title)));
            l.xalign = 0;
            if (r > 0) l.margin_top = 8;
            attach (l, 0, r++, 2, 1);
        }

        public void hint (string s) { attach (text (s, true), 0, r++, 2, 1); }

        /* a widget across both columns */
        public void wide (Gtk.Widget w) { attach (w, 0, r++, 2, 1); }

        /* label (with an optional icon) on the left, control on the right;
         * returns the left side, e.g. to grey it out with the control */
        public Gtk.Widget row (string label, Gtk.Widget w, IconKind? icon = null) {
            var l = text (label);
            l.wrap = false;      /* one line, like Budgie's own settings rows */
            l.hexpand = true;
            Gtk.Widget left = l;
            if (icon != null) {
                var box = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 8);
                var ic = new FlatIcon (icon);
                ic.shadow = false;
                ic.set_pixel_size (18);
                box.pack_start (ic, false, false, 0);
                box.pack_start (l, true, true, 0);
                left = box;
            }
            w.halign = Gtk.Align.END;
            w.valign = Gtk.Align.CENTER;
            attach (left, 0, r, 1, 1);
            attach (w, 1, r++, 1, 1);
            return left;
        }

        public Gtk.Widget switch_row (string label, string prop, IconKind? icon = null) {
            var sw = new Gtk.Switch ();
            target.bind_property (prop, sw, "active", BOTH);
            return row (label, sw, icon);
        }

        public Gtk.SpinButton spin_row (string label, string prop, double min, double max, double step,
                                        uint digits = 0, string? tip = null) {
            var sp = new Gtk.SpinButton.with_range (min, max, step);
            sp.digits = digits;
            sp.width_chars = digits > 0 ? 8 : 4;
            sp.tooltip_text = tip;
            target.bind_property (prop, sp, "value", BOTH);
            row (label, sp);
            return sp;
        }

        /* an entry across both columns, under the switch it belongs to */
        public Gtk.Entry wide_entry (string prop, string? tip = null) {
            var en = new Gtk.Entry ();
            en.hexpand = true;
            en.tooltip_text = tip;
            target.bind_property (prop, en, "text", BOTH);
            wide (en);
            return en;
        }

        public Gtk.Entry entry_row (string label, string prop, string? tip = null, string? placeholder = null) {
            var en = new Gtk.Entry ();
            en.width_chars = 14;
            en.tooltip_text = tip;
            en.placeholder_text = placeholder;
            target.bind_property (prop, en, "text", BOTH);
            row (label, en);
            return en;
        }

        public void font_row (string label, string prop) {
            var bt = new Gtk.FontButton ();
            bt.use_font = true;
            bt.use_size = true;
            target.bind_property (prop, bt, "font", BOTH);
            row (label, bt);
        }

        public void color_row (string label, string prop) {
            var bt = new Gtk.ColorButton ();
            bt.use_alpha = true;
            target.bind_property (prop, bt, "rgba", BOTH,
                (b, from, ref to) => {
                    var c = Gdk.RGBA ();
                    if (!c.parse (from.get_string ())) return false;
                    to.set_boxed (&c);
                    return true;
                },
                (b, from, ref to) => {
                    to.set_string (((Gdk.RGBA*) from.get_boxed ())->to_string ());
                    return true;
                });
            row (label, bt);
        }

        /* int property ↔ combo whose ids are the numbers */
        public Gtk.ComboBoxText int_choice_row (string label, string prop, int[] values, string[] titles) {
            var cb = new Gtk.ComboBoxText ();
            for (int i = 0; i < values.length; i++) cb.append (values[i].to_string (), titles[i]);
            target.bind_property (prop, cb, "active-id", BOTH,
                (b, from, ref to) => { to.set_string (from.get_int ().to_string ()); return true; },
                (b, from, ref to) => {
                    int64 v = 0;
                    if (!int64.try_parse (from.get_string () ?? "", out v)) return false;
                    to.set_int ((int) v);
                    return true;
                });
            row (label, cb);
            return cb;
        }

        /* hours across a sun graph */
        public Gtk.ComboBoxText graph_hours_row (string prop) {
            int[] hours = { 12, 24, 48 };
            string[] titles = {};
            foreach (var h in hours) titles += dngettext (GETTEXT_DOMAIN, "%d hour", "%d hours", h).printf (h);
            return int_choice_row (_("Hours shown"), prop, hours, titles);
        }

        /* Twilight property: off / civil / nautical / astronomical */
        public Gtk.ComboBoxText twilight_row (string label, string prop, IconKind? icon = null) {
            return enum_row (label, prop, typeof (Twilight),
                             { "none", "civil", "nautical", "astronomical" },
                             { _("Off"), _("Civil (−6°)"), _("Nautical (−12°)"), _("Astronomical (−18°)") },
                             icon);
        }

        /* enum property ↔ combo of its nicks */
        public Gtk.ComboBoxText enum_row (string label, string prop, Type enum_type, string[] ids, string[] titles,
                                          IconKind? icon = null) {
            var cb = new Gtk.ComboBoxText ();
            for (int i = 0; i < ids.length; i++) cb.append (ids[i], titles[i]);
            target.bind_property (prop, cb, "active-id", BOTH,
                (b, from, ref to) => {
                    to.set_string (KeyFileIO.nick (enum_type, from.get_enum ()));
                    return true;
                },
                (b, from, ref to) => {
                    int v;
                    if (!KeyFileIO.from_nick (enum_type, from.get_string () ?? "", out v)) return false;
                    to.set_enum (v);
                    return true;
                });
            row (label, cb, icon);
            return cb;
        }

        /* latitude/longitude, used by both settings pages */
        public Gtk.Widget[] location_rows () {
            /* Translators: one-letter compass points, on a small button */
            var lat = new Coordinate (target, "latitude", 90, C_("compass", "N"), C_("compass", "S"),
                                      _("North or south, click to switch"));
            var lon = new Coordinate (target, "longitude", 180, C_("compass", "E"), C_("compass", "W"),
                                      _("East or west, click to switch"));
            row (_("Latitude"), lat);
            row (_("Longitude"), lon);
            return { lat, lon };
        }
    }

    /* A button that flips the hemisphere, then degrees:  [N][ 52.2297 ]
     * Stored as one signed number (north and east positive). */
    public class Coordinate : Gtk.Box {
        private Object target;
        private string prop;
        private Gtk.SpinButton spin;
        private Gtk.Button side;
        private string pos_label;
        private string neg_label;
        private bool negative = false;
        private bool syncing = false;

        public Coordinate (Object target, string prop, double max, string pos_label, string neg_label,
                           string side_tip) {
            Object (orientation: Gtk.Orientation.HORIZONTAL, spacing: 0);
            this.target = target;
            this.prop = prop;
            this.pos_label = pos_label;
            this.neg_label = neg_label;
            get_style_context ().add_class (Gtk.STYLE_CLASS_LINKED);

            spin = new Gtk.SpinButton.with_range (0, max, 0.01);
            spin.digits = 4;
            spin.width_chars = 8;
            side = new Gtk.Button.with_label (pos_label);
            Ui.narrow (side, 4, 16);
            side.tooltip_text = side_tip;
            pack_start (side, false, false, 0);
            pack_start (spin, false, false, 0);

            spin.value_changed.connect (push);
            side.clicked.connect (() => { negative = !negative; push (); });
            target.notify[prop].connect (pull);
            destroy.connect (() => SignalHandler.disconnect_by_data (target, this));
            pull ();
        }

        private void push () {
            if (syncing) return;
            double v = spin.value * (negative ? -1 : 1);
            syncing = true;
            target.set (prop, v);
            show_side ();
            syncing = false;
        }

        private void pull () {
            if (syncing) return;
            double v;
            target.get (prop, out v);
            syncing = true;
            negative = v < 0;
            spin.value = v.abs ();
            show_side ();
            syncing = false;
        }

        private void show_side () { side.label = negative ? neg_label : pos_label; }
    }
}
