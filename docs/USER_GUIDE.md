# APX Flight Manager user guide

Connecting, planning, vehicle setup and maps. Video has its own page: [VIDEO.md](VIDEO.md). Moved from the top-level README.

![Fly view: hexacopter flying a spray mission in AUTO](images/flight_manager_fly_hex_auto.png)

## 7. Connecting to a vehicle

The app opens on the **Fly** view. With no vehicle connected it shows the connect
form over the map; once connected you get the status rail, alerts, cockpit
instruments and the action stack (slide to arm / take off / return home).
Long‑press the map in Guided to fly to a point. **Link** shows transport statistics
and what the connected firmware supports; **Plan** and **Vehicle** are described below;
**Settings** holds app options (Silver/Graphite theme, units, audio, maps and offline, video, about).

**APX SITL on the same machine** (from the `apx` firmware repository):
```bash
python3 sitl/sim_vehicle.py --vehicle quad_x --sim builtin
```
Then in the app, either:
- **TCP** → host `127.0.0.1`, port `5760` (recommended), or
- **UDP listen** → port `14550`. Only one program can listen on 14550, so close
  Standard GCS first.

**APX on another machine** (companion computer, Wi‑Fi): TCP to that machine's IP,
port `5760`.

---

## 8. Planning a mission (Plan)

![Plan view: spray survey downloaded from the vehicle, sprayer item selected](images/flight_manager_plan_spray_mission.png)

The tools on the right of the Plan map add elements; the panel on the left lists them in
flight order (drag to reorder) and edits the selected one. When a vehicle is connected
it is drawn on the map, the map centres on it once (for an empty plan), and the
locate button centres on it again.

- **Waypoint**: tap the map. Per waypoint: altitude, speed, corner radius, optional
  heading, and payload actions on arrival (e.g. sprayer on, gimbal −45°).
- **Survey**: tap the corners of the field, then *Finish*. Set pass spacing (or use
  *Spacing from swath width*), pass direction (*Along longest edge* is the default),
  run‑in/run‑out, start side, and the payload (on along the passes only, or for the
  whole survey).
- **Corridor**: tap points along a road/canal/line; set width and lane spacing. Lanes
  round the outside of sharp corners and are trimmed on the inside, so they never loop
  back; where a hairpin is narrower than the corridor, the inner lanes skip that stretch.
- **Orbit**: tap the centre, then set radius, angle to fly (360° = one turn), CW/CCW,
  *leg angle* (the circle is flown as straight legs of this many degrees) and heading:
  along travel, at the centre, outward or fixed. APX turns by stopping, so "centre" and
  "outward" stop once per leg; a larger leg angle means fewer stops.
- **Action / Payload / Land** buttons add a speed change, a turn, a payload switch or a
  landing after the selected element.
- Drag waypoints, corners, path points and the orbit's radius handle on the map; tap a
  **+** between corners to add one. To delete a corner or path point, double‑click it,
  or right‑click it (long‑press on touch screens) and choose *Delete point*.
- Move a whole survey, corridor or orbit: drag its centre handle (four arrows), or drag
  its icon when it isn't selected.
- The bin button deletes every waypoint, or every item, in one step (*Undo* restores).
- **Convert to waypoints** turns a pattern into its individual items so each can be edited.
- Warnings and errors are listed under the summary; errors block *Upload*. The planner
  warns when APX 0.1 would ignore something (e.g. a servo payload other than the sprayer
  pump/spinner inside a mission).
- **Upload** sends the mission and reads it back to confirm; **Download** reads the
  vehicle's mission into the editor. **Resume…** (after a mission was interrupted)
  uploads a mission that continues from a chosen item.
- File menu (…): new, open/save `.apxplan`, open/export APX Flight Manager `.plan` and
  Standard GCS `.waypoints`. The working plan is also saved automatically.

## 9. Vehicle setup (Vehicle)

![Vehicle → Sprayer: pump and spinner parameters in plain units](images/flight_manager_vehicle_sprayer.png)

- **Payloads**: the devices on the drone (sprayer, spreader/seeder, servo or relay,
  gimbal) with their outputs and PWM values, plus test buttons when connected. Plans
  offer these on every waypoint and pattern.
- **Sprayer, Mission & navigation, Landing & return, Battery & safety, Frame & motors,
  Tuning, Flight modes**: the APX parameters in plain units (m/s, m, °) with the
  firmware's own ranges and descriptions; a reset button appears on changed values.
- Parameters are read on connect; a progress capsule shows the count on every page and
  offers *Retry* if some could not be read.
- **All parameters**: search, *changed only*, save to file / apply a file.
- APX 0.1 does not store parameters across reboots: save a file and apply it after
  power‑up.

## 10. Maps and overlays

Open **Map layers** (the layers button on the right of the Fly view).

- **Base maps**: OpenStreetMap (default), OpenTopoMap, Esri imagery/topographic, Google
  (roadmap, satellite, hybrid, terrain), Azure Maps, Mapbox, MapTiler, Tianditu, Gaode and
  Baidu. Maps marked *needs key* work once you paste a key in **Settings → Maps**; keys stay
  on this computer and are only sent to their own service. Gaode and Baidu draw in China's
  offset datums; the app reprojects them so they line up with GPS (inside China).
- **Offline**: every tile you view is cached (`tiles.db` in the app data folder; the limit
  is in Settings). *Offline mode* uses only cached tiles. *Download visible area* works for
  custom sources (OSM, Google, Esri and the other public services don't permit bulk
  download). For planned offline work, add an **MBTiles** file or a **tile folder** in
  Settings → Maps → Offline map files.
- **Custom sources**: Settings → Maps → *Add XYZ or WMS source* (`{z} {x} {y}`, `{-y}` for
  TMS, `{s}` for a/b/c subdomains, `{q}` for quadkeys; WMS is requested in EPSG:3857).
- **Share tiles on the local network** lets a tablet use this computer's cache at the
  address shown in Settings.
- **Overlays** (*Add overlay…*):
  - **GeoTIFF**: EPSG 4326, 3857 or WGS 84 / UTM; 8‑bit colour or 16‑bit/float elevation.
    Not yet: BigTIFF (files over 4 GB).
  - **Image (PNG/JPG)**: uses the georeference next to the image when there is one — a
    GDAL/QGIS `.aux.xml` (as written by "Save as PNG") or a world file
    (`.pgw`/`.jgw`/`.wld`, plus `.prj` if projected); otherwise you place it by centre + size + rotation or by four
    corner coordinates, then fine‑tune with *Adjust corners* by dragging on the map.
  - **Shapefile**: pick the `.shp` (its `.dbf`, `.prj`, `.cpg` are picked up from the same
    folder) or a `.zip`. On Android pick all the parts together or use a zip. Tap a
    feature to see its attributes.
  - **GeoJSON** (`.geojson`, `.json`): FeatureCollection, a single Feature or a bare geometry;
    points, lines and polygons (with holes), their Multi‑ forms and GeometryCollections. Coordinates
    are WGS 84 longitude/latitude as the standard requires; older files that name a CRS
    (`"crs": … "EPSG:32643"`, as GDAL/QGIS write) are reprojected when it is EPSG 4326, 3857 or
    WGS 84 / UTM. Features without a usable geometry are skipped. Tap a feature to see its
    properties (nested values are shown as JSON).

  Raster overlays are rendered into map tiles in the background (progress shows in the
  list), so large images stay smooth to pan.
