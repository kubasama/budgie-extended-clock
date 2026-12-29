// SPDX-License-Identifier: GPL-2.0-or-later

/* World clocks: time zones with a name to show, kept in Config.world_clocks
 * as "Europe/London|London;Asia/Tokyo|Tokyo". */

namespace ExtendedClock {

    public class WorldClock {
        public string zone;
        public string name;
        private TimeZone? tz = null;
        private bool tz_known = false;

        public WorldClock (string zone, string name) {
            this.zone = zone;
            this.name = name != "" ? name : default_name (zone);
        }

        /* "America/New_York" → "New York" */
        public static string default_name (string zone) {
            var last = zone.contains ("/") ? zone.substring (zone.last_index_of ("/") + 1) : zone;
            return last.replace ("_", " ");
        }

        /* looked up once: each lookup reads the zone file */
        public TimeZone? time_zone () {
            if (!tz_known) {
                tz_known = true;
                try {
                    tz = new TimeZone.identifier (zone);
                } catch (Error e) {
                    tz = null;
                }
            }
            return tz;
        }

        public static WorldClock[] parse (string s) {
            WorldClock[] list = {};
            foreach (var item in s.split (";")) {
                var parts = item.split ("|", 2);
                var zone = parts[0].strip ();
                if (zone == "") continue;
                list += new WorldClock (zone, parts.length > 1 ? parts[1].strip () : "");
            }
            return list;
        }

        public static string join (WorldClock[] list) {
            string[] parts = {};
            foreach (var c in list) parts += "%s|%s".printf (c.zone, c.name.replace (";", ",").replace ("|", "/"));
            return string.joinv (";", parts);
        }

        /* seconds ahead of local time at `now`; 0 for an unknown zone */
        public int offset_seconds (DateTime now) {
            var tz = time_zone ();
            if (tz == null) return 0;
            return (int) ((now.to_timezone (tz).get_utc_offset () - now.get_utc_offset ()) / TimeSpan.SECOND);
        }

        /* "+6h", "−1h", "+5h 30m", "same time" against local time at `now` */
        public string offset_text (DateTime now) {
            if (time_zone () == null) return _("unknown zone");
            int diff = offset_seconds (now);
            if (diff == 0) return _("same time");
            return (diff > 0 ? "+" : "−") + Fmt.short_hm (diff.abs () / 60);
        }
    }

    namespace Zones {
        private string[]? cache = null;
        private const string[] REGIONS = {
            "Africa", "America", "Antarctica", "Arctic", "Asia", "Atlantic",
            "Australia", "Europe", "Indian", "Pacific",
        };

        /* every zone id the system knows, sorted, for completion. From the
         * zone tables when present, else by walking /usr/share/zoneinfo. */
        public string[] all () {
            if (cache != null) return cache;
            var found = new GenericSet<string> (str_hash, str_equal);
            foreach (var tab in new string[] { "/usr/share/zoneinfo/zone1970.tab", "/usr/share/zoneinfo/zone.tab" }) {
                string data;
                try { FileUtils.get_contents (tab, out data); } catch (Error e) { continue; }
                foreach (var line in data.split ("\n")) {
                    if (line.has_prefix ("#")) continue;
                    var cols = line.split ("\t");
                    if (cols.length >= 3) found.add (cols[2].strip ());
                }
            }
            if (found.length < 50)
                foreach (var region in REGIONS) walk ("/usr/share/zoneinfo/" + region, region, found, 0);
            found.add ("UTC");
            var list = new GenericArray<string> ();
            found.foreach ((z) => list.add (z));
            list.sort (strcmp);
            cache = list.data;
            return cache;
        }

        private void walk (string dir, string prefix, GenericSet<string> found, int depth) {
            if (depth > 2) return;
            Dir d;
            try { d = Dir.open (dir); } catch (FileError e) { return; }
            string? name;
            while ((name = d.read_name ()) != null) {
                var path = Path.build_filename (dir, name);
                var id = prefix + "/" + name;
                if (FileUtils.test (path, FileTest.IS_DIR)) walk (path, id, found, depth + 1);
                else if (name[0].isupper ()) found.add (id);
            }
        }

        private string norm (string s) { return s.strip ().down ().replace ("_", " "); }

        private bool valid (string id) {
            try {
                return new TimeZone.identifier (id) != null;
            } catch (Error e) {
                return false;
            }
        }

        /* "Asia/Tokyo", "tokyo", "New York", "new_york" → a zone id, or null.
         * Exact ids first, then city names, then any zone containing it. */
        public string? resolve (string input) {
            var want = norm (input);
            if (want == "") return null;
            foreach (var id in all ()) if (norm (id) == want) return id;
            foreach (var id in all ()) if (norm (WorldClock.default_name (id)) == want) return id;
            string? partial = null;
            foreach (var id in all ()) {
                if (norm (id).contains (want)) {
                    if (partial != null) return null;   /* ambiguous */
                    partial = id;
                }
            }
            if (partial != null) return partial;
            /* something the tables don't list but GLib knows, e.g. Etc/GMT+3 */
            return input.contains ("/") && valid (input.strip ()) ? input.strip () : null;
        }
    }
}
