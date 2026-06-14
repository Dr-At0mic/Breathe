import { createParamDecorator, ExecutionContext } from '@nestjs/common';

export type ClientGeoContext = {
  lat?: number;
  lon?: number;
  accuracyM?: number;
  label?: string;
  source?: string;
};

export const ClientGeo = createParamDecorator(
  (_data: unknown, ctx: ExecutionContext): ClientGeoContext | undefined => {
    const req = ctx.switchToHttp().getRequest();
    return req.clientContext as ClientGeoContext | undefined;
  },
);
