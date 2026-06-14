import { createContext, useContext, useEffect, useState, type ReactNode } from 'react';
import type { AirQualityParams } from '../types';

interface GeoCtx {
  lat: number | null;
  lon: number | null;
  label: string;
  source: string;
  setGeo: (lat: number, lon: number, label?: string, source?: string) => void;
  params: () => AirQualityParams;
}

const Ctx = createContext<GeoCtx | null>(null);

const DEFAULT = { lat: 28.6139, lon: 77.209, label: 'Delhi', source: 'default' };

export function GeoProvider({ children }: { children: ReactNode }) {
  const stored = JSON.parse(localStorage.getItem('geo') || 'null') ?? DEFAULT;
  const [lat, setLat] = useState<number | null>(stored.lat);
  const [lon, setLon] = useState<number | null>(stored.lon);
  const [label, setLabel] = useState(stored.label || 'Current location');
  const [source, setSource] = useState(stored.source || 'unknown');

  const setGeo = (la: number, lo: number, lab = 'Current location', src = 'gps') => {
    setLat(la); setLon(lo); setLabel(lab); setSource(src);
    localStorage.setItem('geo', JSON.stringify({ lat: la, lon: lo, label: lab, source: src }));
  };

  useEffect(() => {
    if (navigator.geolocation) {
      navigator.geolocation.getCurrentPosition(
        (p) => setGeo(p.coords.latitude, p.coords.longitude, 'GPS location', 'gps'),
        () => { /* keep default */ },
        { enableHighAccuracy: false, timeout: 8000 },
      );
    }
  }, []);

  const params = () => ({ lat: lat ?? undefined, lon: lon ?? undefined, units: 'metric' });

  return (
    <Ctx.Provider value={{ lat, lon, label, source, setGeo, params }}>
      {children}
    </Ctx.Provider>
  );
}

export function useGeo() {
  const c = useContext(Ctx);
  if (!c) throw new Error('useGeo outside provider');
  return c;
}
