/** UI-only mode: no API calls; load fixtures from src/data/*.json */
export const isDummyDataEnabled =
  import.meta.env.VITE_ENABLE_DUMMY_DATA === 'true';
