import { Injectable } from '@nestjs/common';
import { GeocodingAdapter, PlaceResult } from './geocoding.adapter';

@Injectable()
export class GeocodingStubAdapter implements GeocodingAdapter {
  async search(
    query: string,
    limit = 10,
    _types?: string,
  ): Promise<PlaceResult[]> {
    // Stub: return mock results. Replace with Google/Mapbox API.
    const q = query.toLowerCase();
    const mock: Record<string, PlaceResult> = {
      'new york': {
        placeId: 'ChIJOwg_06VPwokRYv534QaPC8g',
        displayName: 'New York, NY',
        address: 'New York, NY, USA',
        lat: 40.7128,
        lon: -74.006,
        type: 'locality',
      },
      sydney: {
        placeId: 'ChIJP3Sa8ziYEmsRfmez6slMhAE',
        displayName: 'Sydney, Australia',
        address: 'Sydney NSW, Australia',
        lat: -33.8688,
        lon: 151.2093,
        type: 'locality',
      },
      'san francisco': {
        placeId: 'ChIJIQBpAG2ahYAR_6128GcTUEo',
        displayName: 'San Francisco, CA',
        address: 'San Francisco, CA, USA',
        lat: 37.7749,
        lon: -122.4194,
        type: 'locality',
      },
      kyoto: {
        placeId: 'ChIJ8S_mLdxKGGAR3G6O0XkJIn8',
        displayName: 'Kyoto, Japan',
        address: 'Kyoto, Japan',
        lat: 35.0116,
        lon: 135.7681,
        type: 'locality',
      },
      singapore: {
        placeId: 'ChIJdQOY5iZwjEcRkB85S3fNoyo',
        displayName: 'Singapore',
        address: 'Singapore',
        lat: 1.3521,
        lon: 103.8198,
        type: 'locality',
      },
    };
    const matches = Object.entries(mock).filter(([k]) =>
      q.includes(k) || k.includes(q),
    );
    return matches.slice(0, limit).map(([, v]) => ({
      ...v,
      bounds: {
        north: v.lat + 0.2,
        south: v.lat - 0.2,
        east: v.lon + 0.2,
        west: v.lon - 0.2,
      },
    }));
  }

  private mockPlaces(): Record<string, PlaceResult> {
    return {
      ChIJOwg_06VPwokRYv534QaPC8g: {
        placeId: 'ChIJOwg_06VPwokRYv534QaPC8g',
        displayName: 'New York, NY',
        address: 'New York, NY, USA',
        lat: 40.7128,
        lon: -74.006,
        type: 'locality',
        bounds: { north: 40.9, south: 40.5, east: -73.7, west: -74.3 },
      },
      ChIJP3Sa8ziYEmsRfmez6slMhAE: {
        placeId: 'ChIJP3Sa8ziYEmsRfmez6slMhAE',
        displayName: 'Sydney, Australia',
        address: 'Sydney NSW, Australia',
        lat: -33.8688,
        lon: 151.2093,
        type: 'locality',
        bounds: { north: -33.5, south: -34.2, east: 151.5, west: 150.8 },
      },
      ChIJIQBpAG2ahYAR_6128GcTUEo: {
        placeId: 'ChIJIQBpAG2ahYAR_6128GcTUEo',
        displayName: 'San Francisco, CA',
        address: 'San Francisco, CA, USA',
        lat: 37.7749,
        lon: -122.4194,
        type: 'locality',
        bounds: { north: 37.9, south: 37.6, east: -122.3, west: -122.5 },
      },
      ChIJ8S_mLdxKGGAR3G6O0XkJIn8: {
        placeId: 'ChIJ8S_mLdxKGGAR3G6O0XkJIn8',
        displayName: 'Kyoto, Japan',
        address: 'Kyoto, Japan',
        lat: 35.0116,
        lon: 135.7681,
        type: 'locality',
        bounds: { north: 35.2, south: 34.8, east: 136, west: 135.5 },
      },
      ChIJdQOY5iZwjEcRkB85S3fNoyo: {
        placeId: 'ChIJdQOY5iZwjEcRkB85S3fNoyo',
        displayName: 'Singapore',
        address: 'Singapore',
        lat: 1.3521,
        lon: 103.8198,
        type: 'locality',
        bounds: { north: 1.5, south: 1.1, east: 104, west: 103.6 },
      },
    };
  }

  async getPlaceDetails(placeId: string): Promise<PlaceResult | null> {
    return this.mockPlaces()[placeId] ?? null;
  }

  async reverseGeocode(lat: number, lon: number): Promise<PlaceResult | null> {
    const labels: Record<string, string> = {
      '40.71,-74.00': 'New York, NY',
      '-33.86,151.20': 'Sydney, Australia',
      '37.77,-122.41': 'San Francisco, CA',
      '35.01,135.76': 'Kyoto, Japan',
      '1.35,103.81': 'Singapore',
    };
    const key = `${lat.toFixed(2)},${lon.toFixed(2)}`;
    const label = labels[key] ?? `Location (${lat.toFixed(2)}, ${lon.toFixed(2)})`;
    return {
      placeId: `rev-${lat}-${lon}`,
      displayName: label,
      address: label,
      lat,
      lon,
      bounds: { north: lat + 0.1, south: lat - 0.1, east: lon + 0.1, west: lon - 0.1 },
    };
  }
}
