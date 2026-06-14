import { AdminOpsService } from './admin-ops.service';

describe('AdminOpsService', () => {
  const userRepo = {
    findAndCount: jest.fn(),
  };
  const tripRepo = {
    findAndCount: jest.fn(),
  };
  const service = new AdminOpsService(userRepo as never, tripRepo as never);

  beforeEach(() => jest.clearAllMocks());

  it('lists users with capped pagination', async () => {
    userRepo.findAndCount.mockResolvedValue([[{ id: 'u1', email: 'a@b.c' }], 1]);
    const result = await service.listUsers(500, 0);
    expect(result.total).toBe(1);
    expect(userRepo.findAndCount).toHaveBeenCalledWith(
      expect.objectContaining({ take: 200, skip: 0 }),
    );
  });

  it('lists trips with user summary', async () => {
    tripRepo.findAndCount.mockResolvedValue([
      [
        {
          id: 't1',
          tripName: 'Delhi',
          destination: 'Delhi',
          status: 'upcoming',
          transportMode: 'plane',
          userId: 'u1',
          user: { email: 'a@b.c', displayName: 'Alex' },
        },
      ],
      1,
    ]);
    const result = await service.listTrips(10, 0, 'upcoming');
    expect(result.items[0].userEmail).toBe('a@b.c');
    expect(tripRepo.findAndCount).toHaveBeenCalledWith(
      expect.objectContaining({ where: { status: 'upcoming' } }),
    );
  });
});
