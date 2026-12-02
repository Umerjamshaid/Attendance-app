import { adminClient, ApiError, handle } from '../_shared/server.ts';
import { text } from '../_shared/validation.ts';

Deno.serve(handle(async (_req, input) => {
  const email = text(input.email, 254, /^[^\s@]+@[^\s@]+\.[^\s@]+$/).toLowerCase();
  const token = text(input.captcha_token, 2048);
  const secret = Deno.env.get('OWNER_SIGNUP_TURNSTILE_SECRET');
  const hostname = Deno.env.get('OWNER_SIGNUP_HOSTNAME');
  if (!secret || !hostname) throw new ApiError(503, 'signup_unavailable');

  const response = await fetch('https://challenges.cloudflare.com/turnstile/v0/siteverify', {
    method: 'POST',
    body: new URLSearchParams({ secret, response: token }),
    signal: AbortSignal.timeout(8000),
  });
  if (!response.ok) throw new ApiError(503, 'signup_unavailable');
  const result = await response.json();
  if (result?.success !== true || result.hostname !== hostname || result.action !== 'owner_signup') {
    throw new ApiError(400, 'captcha_required');
  }

  const db = adminClient();
  const { data: reservation, error: reservationError } = await db.rpc('reserve_self_serve_signup', {
    p_email: email, p_token: token,
  });
  if (reservationError) throw reservationError;
  if (reservation === 'captcha_required') throw new ApiError(400, 'captcha_required');
  if (reservation === 'signup_rate_limited') throw new ApiError(429, 'signup_rate_limited');
  if (reservation !== 'reserved') throw new ApiError(503, 'signup_unavailable');

  // Auth verifies the address; this request never provisions a membership.
  const { error } = await db.auth.admin.inviteUserByEmail(email, {
    redirectTo: 'workcheck://auth/callback',
    data: { password_set: false },
  });
  if (error?.code === 'over_email_send_rate_limit') {
    throw new ApiError(429, 'signup_rate_limited');
  }
  if (error && !['email_exists', 'user_already_exists'].includes(error.code ?? '')) {
    throw new ApiError(503, 'signup_unavailable');
  }
  return { accepted: true };
}));
