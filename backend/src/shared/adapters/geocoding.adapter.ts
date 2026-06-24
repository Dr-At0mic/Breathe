export interface PlaceResult {
  placeId: string;
  displayName: string;
  address: string;
  lat: number;
  lon: number;
  type?: string;
  bounds?: { north: number; south: number; east: number; west: number };
}

export interface GeocodingAdapter {
  search(query: string, limit?: number, types?: string): Promise<PlaceResult[]>;
  getPlaceDetails(placeId: string): Promise<PlaceResult | null>;
  reverseGeocode(lat: number, lon: number): Promise<PlaceResult | null>;
}
