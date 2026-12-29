// SPDX-License-Identifier: GPL-2.0-or-later

/* A mini screen to drag the clock around on. The third of the screen it is
 * dropped in decides the corner or edge it sticks to. It edits the
 * MonitorConfig directly; the settings page hears about it through Config. */

namespace ExtendedClock {

    public class PositionPreview : Gtk.DrawingArea {
        private MonitorConfig? mc = null;
        private int mon_w = 1920;
        private int mon_h = 1080;
        private int clock_w = 300;
        private int clock_h = 150;

        private bool dragging = false;
        private double grab_dx = 0;
        private double grab_dy = 0;
        private double drag_x = 0;
        private double drag_y = 0;

        public PositionPreview () {
            set_size_request (220, 150);
            hexpand = true;
            add_events (Gdk.EventMask.BUTTON_PRESS_MASK | Gdk.EventMask.BUTTON_RELEASE_MASK
                        | Gdk.EventMask.POINTER_MOTION_MASK);
        }

        public void set_target (MonitorConfig? mc, int mon_w, int mon_h, int clock_w, int clock_h) {
            this.mc = mc;
            this.mon_w = int.max (mon_w, 100);
            this.mon_h = int.max (mon_h, 100);
            this.clock_w = clock_w.clamp (10, this.mon_w);
            this.clock_h = clock_h.clamp (10, this.mon_h);
            sensitive = mc != null;
            queue_draw ();
        }

        private static string anchor_title (Anchor a) {
            switch (a) {
            case Anchor.TOP_LEFT:     return _("top left");
            case Anchor.TOP:          return _("top");
            case Anchor.TOP_RIGHT:    return _("top right");
            case Anchor.LEFT:         return _("left");
            case Anchor.RIGHT:        return _("right");
            case Anchor.BOTTOM_LEFT:  return _("bottom left");
            case Anchor.BOTTOM:       return _("bottom");
            case Anchor.BOTTOM_RIGHT: return _("bottom right");
            default:                  return _("middle");
            }
        }

        private void frame (out double scale, out double ox, out double oy) {
            int w = get_allocated_width (), h = get_allocated_height ();
            double pad = 12, caption = 16;
            scale = double.min ((w - 2 * pad) / mon_w, (h - 2 * pad - caption) / mon_h);
            ox = (w - mon_w * scale) / 2.0;
            oy = (h - caption - mon_h * scale) / 2.0;
        }

        private void clock_pos (out double x, out double y) {
            if (dragging) { x = drag_x; y = drag_y; return; }
            var a = mc.position;
            x = a.is_left () ? mc.offset_x : (a.is_right () ? mon_w - clock_w - mc.offset_x : (mon_w - clock_w) / 2.0);
            y = a.is_top () ? mc.offset_y : (a.is_bottom () ? mon_h - clock_h - mc.offset_y : (mon_h - clock_h) / 2.0);
        }

        private void to_monitor (double wx, double wy, out double mx, out double my) {
            double s, ox, oy;
            frame (out s, out ox, out oy);
            mx = (wx - ox) / s;
            my = (wy - oy) / s;
        }


        public override bool button_press_event (Gdk.EventButton e) {
            if (mc == null || e.button != 1) return false;
            double mx, my, x, y;
            to_monitor (e.x, e.y, out mx, out my);
            clock_pos (out x, out y);
            if (mx >= x && mx <= x + clock_w && my >= y && my <= y + clock_h) {
                grab_dx = mx - x; grab_dy = my - y;
            } else {
                grab_dx = clock_w / 2.0; grab_dy = clock_h / 2.0;
            }
            dragging = true;
            update_from (mx, my);
            return true;
        }

        public override bool motion_notify_event (Gdk.EventMotion e) {
            if (!dragging) return false;
            double mx, my;
            to_monitor (e.x, e.y, out mx, out my);
            update_from (mx, my);
            return true;
        }

        public override bool button_release_event (Gdk.EventButton e) {
            if (!dragging) return false;
            double mx, my;
            to_monitor (e.x, e.y, out mx, out my);
            update_from (mx, my);
            dragging = false;          /* snap to the stored anchor + offsets */
            queue_draw ();
            return true;
        }

        private void update_from (double mx, double my) {
            double x = (mx - grab_dx).clamp (0, mon_w - clock_w);
            double y = (my - grab_dy).clamp (0, mon_h - clock_h);
            drag_x = x; drag_y = y;

            double cx = x + clock_w / 2.0, cy = y + clock_h / 2.0;
            int col = cx < mon_w / 3.0 ? 0 : (cx > mon_w * 2.0 / 3.0 ? 2 : 1);
            int row = cy < mon_h / 3.0 ? 0 : (cy > mon_h * 2.0 / 3.0 ? 2 : 1);
            mc.position = Anchor.from_cell (col, row);
            if (col == 0) mc.offset_x = (int) Math.round (x);
            if (col == 2) mc.offset_x = (int) Math.round (mon_w - clock_w - x);
            if (row == 0) mc.offset_y = (int) Math.round (y);
            if (row == 2) mc.offset_y = (int) Math.round (mon_h - clock_h - y);
            queue_draw ();
        }


        /* n-1 evenly spaced lines each way, pixel-aligned */
        private static void grid_lines (Cairo.Context cr, double ox, double oy, double w, double h, int n) {
            for (int i = 1; i < n; i++) {
                double gx = Math.round (ox + w * i / n) + 0.5, gy = Math.round (oy + h * i / n) + 0.5;
                cr.move_to (gx, oy); cr.line_to (gx, oy + h);
                cr.move_to (ox, gy); cr.line_to (ox + w, gy);
            }
            cr.stroke ();
        }

        public override bool draw (Cairo.Context cr) {
            int w = get_allocated_width (), h = get_allocated_height ();
            cr.set_source_rgb (0.11, 0.11, 0.12);
            cr.rectangle (0, 0, w, h);
            cr.fill ();

            double s, ox, oy;
            frame (out s, out ox, out oy);
            double sw = mon_w * s, shh = mon_h * s;

            cr.set_source_rgb (0.16, 0.16, 0.18);
            cr.rectangle (ox, oy, sw, shh);
            cr.fill ();
            cr.set_line_width (1);
            cr.set_source_rgba (1, 1, 1, 0.05);
            grid_lines (cr, ox, oy, sw, shh, 20);

            /* thirds: the snap zones */
            cr.set_source_rgba (0.29, 0.56, 0.85, 0.30);
            cr.set_dash ({ 4, 4 }, 0);
            grid_lines (cr, ox, oy, sw, shh, 3);
            cr.set_dash (null, 0);

            cr.set_source_rgb (0.29, 0.56, 0.85);
            cr.set_line_width (1.5);
            cr.rectangle (ox, oy, sw, shh);
            cr.stroke ();

            if (mc == null) return true;

            double x, y;
            clock_pos (out x, out y);
            double rx = ox + x * s, ry = oy + y * s, rw = double.max (clock_w * s, 6), rh = double.max (clock_h * s, 4);
            cr.set_source_rgba (0.29, 0.56, 0.85, dragging ? 0.65 : 0.45);
            cr.rectangle (rx, ry, rw, rh);
            cr.fill ();
            cr.set_source_rgb (0.55, 0.75, 1.0);
            cr.set_line_width (1.2);
            cr.rectangle (rx + 0.5, ry + 0.5, rw - 1, rh - 1);
            cr.stroke ();

            /* caption: where it sticks and how far */
            var a = mc.position;
            string[] parts = {};
            if (a.has_x ()) parts += _("%d px").printf (mc.offset_x);
            if (a.has_y ()) parts += _("%d px").printf (mc.offset_y);
            var dist = parts.length > 0 ? string.joinv (", ", parts) : _("centred");
            var layout = create_pango_layout ("%s · %s".printf (anchor_title (a), dist));
            var fd = get_pango_context ().get_font_description ().copy ();
            fd.set_size ((int) (fd.get_size () * 0.85));
            layout.set_font_description (fd);
            int lw, lh;
            layout.get_pixel_size (out lw, out lh);
            cr.set_source_rgba (1, 1, 1, 0.75);
            cr.move_to ((w - lw) / 2.0, h - lh - 1);
            Pango.cairo_show_layout (cr, layout);
            return true;
        }
    }
}
