/** Fixed atmospheric layers — void, grid, scanlines, sun orb. */
export function CyberAtmosphere() {
  return (
    <>
      <div className="cyber-atmosphere" aria-hidden="true">
        <div className="cyber-sun-orb" />
        <div className="cyber-circuit-texture" />
        <div className="cyber-grid-floor" />
      </div>
      <div className="cyber-chromatic-noise" aria-hidden="true" />
      <div className="cyber-scanlines" aria-hidden="true" />
      <div className="cyber-scanline-beam" aria-hidden="true" />
    </>
  );
}
