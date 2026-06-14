import { MapContainer, TileLayer, Polyline, Marker, Popup } from 'react-leaflet';
import L from 'leaflet';
import 'leaflet/dist/leaflet.css';

// Fix default marker icons in Vite
import iconUrl from 'leaflet/dist/images/marker-icon.png';
import iconRetina from 'leaflet/dist/images/marker-icon-2x.png';
import shadowUrl from 'leaflet/dist/images/marker-shadow.png';

const defaultIcon = L.icon({
  iconUrl,
  iconRetinaUrl: iconRetina,
  shadowUrl,
  iconSize: [25, 41],
  iconAnchor: [12, 41],
});
L.Marker.prototype.options.icon = defaultIcon;

type RoutePoint = { lat: number; lon: number };
type RouteShape = {
  origin?: RoutePoint & { label?: string };
  destination?: RoutePoint & { label?: string };
  routes?: Array<{
    geometry?: { coordinates?: Array<[number, number]> };
    distanceKm?: number;
    durationMin?: number;
    label?: string;
  }>;
};

export function TripRouteMap({ route }: { route: RouteShape | null | undefined }) {
  if (!route?.origin || !route?.destination) {
    return <p className="muted">Route unavailable — set origin and destination on the trip.</p>;
  }

  const first = route.routes?.[0];
  let coords: [number, number][] = [];
  const geom = first?.geometry;
  if (geom && typeof geom === 'object' && 'coordinates' in geom) {
    const c = (geom as { coordinates: [number, number][] }).coordinates;
    coords = c.map(([lon, lat]) => [lat, lon]);
  }
  if (coords.length === 0) {
    coords = [
      [route.origin.lat, route.origin.lon],
      [route.destination.lat, route.destination.lon],
    ];
  }
  const center: [number, number] = [
    (route.origin.lat + route.destination.lat) / 2,
    (route.origin.lon + route.destination.lon) / 2,
  ];

  return (
    <div className="map-wrap">
      <MapContainer center={center} zoom={6} scrollWheelZoom={false} style={{ height: 280, width: '100%' }}>
        <TileLayer
          attribution='&copy; <a href="https://www.openstreetmap.org/copyright">OpenStreetMap</a>'
          url="https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png"
        />
        <Polyline positions={coords} color="#1c6d25" weight={4} />
        <Marker position={[route.origin.lat, route.origin.lon]}>
          <Popup>{route.origin.label || 'Origin'}</Popup>
        </Marker>
        <Marker position={[route.destination.lat, route.destination.lon]}>
          <Popup>{route.destination.label || 'Destination'}</Popup>
        </Marker>
      </MapContainer>
      {first && (
        <p className="muted">
          {first.distanceKm != null && `${first.distanceKm.toFixed(1)} km`}
          {first.durationMin != null && ` · ~${Math.round(first.durationMin)} min`}
          {first.label && ` · ${first.label}`}
        </p>
      )}
    </div>
  );
}
