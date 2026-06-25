import type { HomeBundle, UserBrief } from '../types';
import homeBundle from './dummy-home-bundle.json';
import dummyUser from './dummy-user.json';
import forecastExtras from './dummy-forecast-extras.json';
import composition from './dummy-composition.json';

export function getDummyHomeBundle(): HomeBundle {
  return homeBundle as HomeBundle;
}

export function getDummyUser(): UserBrief {
  return dummyUser as UserBrief;
}

export function getDummyHourly(hours = 24) {
  const slots = (homeBundle as HomeBundle).hourly?.slots ?? [];
  return { slots: slots.slice(0, hours) };
}

export function getDummyDaily() {
  return (homeBundle as HomeBundle).daily ?? { days: [] };
}

export function getDummyRecommendations() {
  const bundle = homeBundle as HomeBundle;
  const rec = bundle.recommendations as { structured?: { content?: string }; tips?: string[]; summary?: string };
  return {
    summary: rec?.structured?.content ?? bundle.current?.insights?.summary ?? '',
    tips: bundle.current?.insights?.tips ?? rec?.tips ?? [],
    structured: rec?.structured,
  };
}

export function getDummyForecastExtras() {
  const bundle = homeBundle as HomeBundle;
  const fromBundle = bundle.forecastExtras as Record<string, unknown> | undefined;
  if (fromBundle && Object.keys(fromBundle).length > 0) {
    return fromBundle;
  }
  return forecastExtras;
}

export function getDummyComposition() {
  return composition as Record<string, { value?: string; unit?: string; progress?: number }>;
}

export function getDummyCurrent() {
  return (homeBundle as HomeBundle).current;
}
