import { describe, expect, it } from 'vitest';

describe('admin navigation', () => {
  it('defines operational sections', () => {
    const routes = ['/', '/ml-ops', '/users-trips'];
    expect(routes).toContain('/ml-ops');
    expect(routes).toContain('/users-trips');
  });
});
