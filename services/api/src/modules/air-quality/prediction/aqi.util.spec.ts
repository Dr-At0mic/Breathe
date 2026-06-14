import { pm25ToUsAqi, aqiLevel, recommendationForAqi } from './aqi.util';

describe('aqi.util', () => {
  it('maps PM2.5 to US AQI', () => {
    expect(pm25ToUsAqi(10)).toBe(42);
    expect(pm25ToUsAqi(0)).toBe(0);
  });

  it('returns category labels', () => {
    expect(aqiLevel(45)).toBe('Good');
    expect(aqiLevel(120)).toBe('Unhealthy for Sensitive Groups');
  });

  it('returns health recommendations', () => {
    expect(recommendationForAqi(30)).toContain('good');
  });
});
