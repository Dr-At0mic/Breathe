/** OSRM Route service JSON (subset). @see https://project-osrm.org/docs/v5.24.0/api/#route-service */
export type OsrmRouteLeg = {
  distance: number;
  duration: number;
  summary?: string;
};

export type OsrmRoute = {
  distance: number;
  duration: number;
  geometry?:
    | string
    | { type: 'LineString'; coordinates: [number, number][] };
  legs?: OsrmRouteLeg[];
};

export type OsrmRouteResponse = {
  code: string;
  message?: string;
  routes: OsrmRoute[];
  waypoints?: unknown[];
};
