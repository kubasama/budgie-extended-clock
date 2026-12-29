// SPDX-License-Identifier: GPL-2.0-or-later

/* A box for a time zone, used for world clocks and the panel's custom
 * timezone. It completes from the system's zones, matching anywhere
 * ("tokyo" finds Asia/Tokyo), and takes a city or a zone id. */

namespace ExtendedClock {

    public class ZoneEntry : Gtk.Entry {
        private const string HINT = N_("Type a city or a zone and press Enter");

        /* a zone was picked from the completion list */
        public signal void picked ();

        /* every zone, shared by all zone boxes */
        private static Gtk.ListStore? zones = null;

        private static Gtk.ListStore zone_model () {
            if (zones == null) {
                zones = new Gtk.ListStore (1, typeof (string));
                foreach (var z in Zones.all ()) {
                    Gtk.TreeIter it;
                    zones.append (out it);
                    zones.set (it, 0, z);
                }
            }
            return zones;
        }

        construct {
            placeholder_text = _("City or zone, e.g. Tokyo");
            tooltip_text = _(HINT);
            hexpand = true;

            var model = zone_model ();
            var c = new Gtk.EntryCompletion ();
            c.model = model;
            c.text_column = 0;
            c.minimum_key_length = 2;
            c.set_match_func ((comp, key, iter) => {
                Value v;
                model.get_value (iter, 0, out v);
                return ((string) v).down ().replace ("_", " ").contains (key.down ().replace ("_", " "));
            });
            c.match_selected.connect ((m, iter) => {
                Value v;
                m.get_value (iter, 0, out v);
                text = (string) v;
                set_position (-1);
                picked ();
                return true;
            });
            completion = c;

            changed.connect (() => {
                get_style_context ().remove_class (Gtk.STYLE_CLASS_ERROR);
                tooltip_text = _(HINT);
            });
        }

        /* the zone id for what is typed, or null with the box marked red
         * and a tooltip saying why */
        public string? resolve () {
            var z = Zones.resolve (text);
            if (z == null) {
                get_style_context ().add_class (Gtk.STYLE_CLASS_ERROR);
                tooltip_text = text.strip () == ""
                    ? _("Type a city or a zone")
                    : _("No single zone matches \"%s\"; pick one from the list").printf (text.strip ());
            }
            return z;
        }
    }
}
