// SPDX-License-Identifier: GPL-2.0-or-later

/* Rows under the clock and in Raven, morning on the left, evening on the right:
 *   sunrise / sunset, dawn / dusk, golden hour ends / starts, day length */

namespace ExtendedClock {

    /* icon + time; hidden when there is no text */
    private class SunItem : Gtk.Box {
        public FlatIcon icon;
        public Gtk.Label label;

        public SunItem (IconKind kind) {
            Object (orientation: Gtk.Orientation.HORIZONTAL, spacing: 0);
            icon = new FlatIcon (kind);
            label = new Gtk.Label (null);
            pack_start (icon, false, false, 0);
            pack_start (label, false, false, 0);
            icon.show ();
            label.show ();
            no_show_all = true;     /* visibility is ours, not the parent's show_all () */
        }

        public void set_text (string? text) {
            visible = text != null;
            if (text != null) label.label = text;
        }
    }

    public class SunRows : Gtk.Box {
        private Gtk.Box row_sun;
        private Gtk.Box row_twilight;
        private Gtk.Box row_golden;
        private Gtk.Box row_day;

        private SunItem sunrise;
        private SunItem sunset;
        private SunItem dawn;
        private SunItem dusk;
        private SunItem golden_am;
        private SunItem golden_pm;
        private SunItem day;
        private bool day_inline = false;

        public SunRows () {
            Object (orientation: Gtk.Orientation.VERTICAL, spacing: 0);
            sunrise   = new SunItem (IconKind.SUN);
            sunset    = new SunItem (IconKind.MOON);
            dawn      = new SunItem (IconKind.DAWN);
            dusk      = new SunItem (IconKind.DUSK);
            golden_am = new SunItem (IconKind.GOLDEN);
            golden_pm = new SunItem (IconKind.GOLDEN);
            day       = new SunItem (IconKind.DAY_LENGTH);

            row_sun      = make_row ({ sunrise, sunset });
            row_twilight = make_row ({ dawn, dusk });
            row_golden   = make_row ({ golden_am, golden_pm });
            row_day      = make_row ({ day });
        }

        private Gtk.Box make_row (SunItem[] row_items) {
            var row = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 0);
            foreach (var it in row_items) row.pack_start (it, false, false, 0);
            row.no_show_all = true;
            pack_start (row, false, false, 0);
            return row;
        }

        /* day length on the sunrise/sunset line instead of its own row,
         * for tight spaces like the panel popover */
        public void put_day_length_inline () {
            if (day_inline) return;
            day_inline = true;
            row_day.remove (day);
            row_sun.pack_start (day, false, false, 0);
        }

        private SunItem[] items () { return { sunrise, sunset, dawn, dusk, golden_am, golden_pm, day }; }
        private Gtk.Box[] rows () { return { row_sun, row_twilight, row_golden, row_day }; }

        public void apply_style (Pango.AttrList attrs, int icon_px, bool shadow, Gtk.Align align) {
            int gap = (int) Math.round (icon_px * 0.30);
            foreach (var it in items ()) {
                it.label.attributes = attrs;
                it.icon.set_pixel_size (icon_px);
                it.icon.shadow = shadow;
                it.spacing = gap;
            }
            /* space between the morning and the evening column */
            sunset.margin_start = dusk.margin_start = golden_pm.margin_start = gap * 3;
            day.margin_start = day_inline ? gap * 3 : 0;
            foreach (var r in rows ()) {
                r.halign = align;
                r.margin_top = (int) Math.round (icon_px * 0.08);
            }
        }

        /* force_sun: Raven shows sunrise/sunset even when the desktop does not */
        public void update (Config cfg, SunDay d, bool force_sun = false) {
            bool any = cfg.show_sun || force_sun;
            row_sun.visible = any;
            row_twilight.visible = any && d.twilight != null;
            row_golden.visible = any && cfg.show_golden_hour;
            row_day.visible = any && cfg.show_day_length && !day_inline;
            if (!any) return;

            bool h24 = cfg.use_24h;
            switch (d.sun.state) {
            case SunState.POLAR_DAY:
                sunrise.set_text (_("polar day"));
                sunset.set_text (null);
                break;
            case SunState.POLAR_NIGHT:
                sunrise.set_text (null);
                sunset.set_text (_("polar night"));
                break;
            default:
                sunrise.set_text (Fmt.time (d.sun.rise_time, h24));
                sunset.set_text (Fmt.time (d.sun.set_time, h24));
                break;
            }

            /* "—" when the sun never reaches that angle today (e.g. white nights) */
            if (d.twilight != null) {
                dawn.set_text (Fmt.time (d.twilight.rise_time, h24));
                dusk.set_text (Fmt.time (d.twilight.set_time, h24));
            }
            golden_am.set_text (Fmt.time (d.golden.rise_time, h24));
            golden_pm.set_text (Fmt.time (d.golden.set_time, h24));

            day.set_text (!day_inline || cfg.show_day_length ? Fmt.hours (d.day_hours) : null);
            day.icon.fraction = d.day_hours / 24.0;
        }
    }
}
