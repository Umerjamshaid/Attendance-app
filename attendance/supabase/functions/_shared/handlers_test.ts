import assert from 'node:assert/strict';

type Handler = (request: Request) => Response | Promise<Response>;
const user = '20000000-0000-4000-8000-000000000001';
const company = '10000000-0000-4000-8000-000000000001';
const requestId = '30000000-0000-4000-8000-000000000001';

/** Imports the actual entrypoint without starting a listening HTTP server. */
async function capture(path: string): Promise<Handler> {
  const serve = Deno.serve;
  let handler: Handler | undefined;
  Deno.serve = ((action: Handler) => { handler = action; return {}; }) as unknown as typeof Deno.serve;
  try { await import(path); } finally { Deno.serve = serve; }
  assert.ok(handler);
  return handler;
}

const manage = await capture('../manage-employees/index.ts');
const submit = await capture('../submit-attendance/index.ts');
const cleanup = await capture('../retention-cleanup/index.ts');
const signup = await capture('../request-owner-signup/index.ts');

interface Scenario {
  duplicateCode?: boolean;
  lookupFailure?: boolean;
  invitation?: { id: string; employee_code: string; user_id: string | null; accepted_at?: string };
  invitePlanError?: string;
  insertPlanError?: string;
  activationPlanError?: string;
  inviteError?: string;
  uploadStatus?: number;
  uploadDisconnect?: boolean;
  finalizeCode?: string;
  finalizePlanError?: string;
  finalizeDisconnect?: boolean;
  claim?: boolean;
  claimPlanError?: string;
  existingCheckIn?: boolean;
  expiredEvidence?: boolean;
  registeredUser?: boolean;
  multipleMemberships?: boolean;
  wrongOffice?: boolean;
  challenge?: object;
  signupReservation?: string;
  noSignupSecret?: boolean;
}

/** Exercises a real handler against isolated Auth, Data and Storage HTTP responses. */
async function run(handler: Handler, scenario: Scenario, input: Record<string, unknown>) {
  const fetch = globalThis.fetch;
  const keys = ['SUPABASE_URL', 'SUPABASE_SECRET_KEY', 'CRON_SECRET',
    'OWNER_SIGNUP_TURNSTILE_SECRET', 'OWNER_SIGNUP_HOSTNAME'];
  const previous = keys.map((key) => Deno.env.get(key));
  Deno.env.set(keys[0], 'https://backend.example.invalid');
  Deno.env.set(keys[1], 'test-only-key');
  Deno.env.set(keys[2], 'test-only-cron-secret');
  if (scenario.noSignupSecret) Deno.env.delete(keys[3]);
  else Deno.env.set(keys[3], 'test-only-turnstile-secret');
  Deno.env.set(keys[4], 'signup.example.invalid');
  const calls: { url: URL; method: string }[] = [];
  let evidenceRead = false;
  globalThis.fetch = async (input, init) => {
    const url = new URL(input instanceof Request ? input.url : String(input));
    const method = init?.method ?? (input instanceof Request ? input.method : 'GET');
    calls.push({ url, method });
    if (url.href === 'https://challenges.cloudflare.com/turnstile/v0/siteverify') {
      assert.equal(method, 'POST');
      assert.equal((init?.body as URLSearchParams).get('response'), 'test-token');
      return Response.json(scenario.challenge ?? {
        success: true, hostname: 'signup.example.invalid', action: 'owner_signup',
      });
    }
    assert.equal(url.origin, 'https://backend.example.invalid');
    let data: unknown;
    let status = 200;
    switch (url.pathname) {
      case '/auth/v1/user':
      case '/auth/v1/invite':
        if (url.pathname === '/auth/v1/invite' && scenario.inviteError) {
          status = 429;
          data = { code: scenario.inviteError, message: 'Test Auth error' };
        } else {
          data = { id: user, aud: 'authenticated', app_metadata: {}, user_metadata: {}, created_at: new Date().toISOString() };
        }
        break;
      case '/rest/v1/memberships':
        if (url.searchParams.has('employee_code')) {
          if (scenario.lookupFailure) { status = 500; data = { code: 'XX000', message: 'Test lookup failure' }; }
          else data = scenario.duplicateCode ? [{ user_id: user }] : [];
        } else {
          data = scenario.wrongOffice ? [] : [{ user_id: user, organization_id: company, role: 'admin', active: true }];
          if (scenario.multipleMemberships && !url.searchParams.has('organization_id')) {
            data = [...data as object[], { user_id: user, organization_id: '10000000-0000-4000-8000-000000000002', role: 'employee', active: true }];
          }
        }
        break;
      case '/rest/v1/employee_invitations':
        data = method === 'GET' ? (scenario.invitation ? [scenario.invitation] : []) : { id: 'invitation', user_id: null };
        if (method === 'PATCH') { status = 204; data = null; }
        if (method === 'POST' && scenario.insertPlanError) {
          status = 400; data = { code: 'P0001', message: scenario.insertPlanError };
        }
        break;
      case '/rest/v1/rpc/assert_office_invite_capacity':
        if (scenario.invitePlanError) {
          status = 400; data = { code: 'P0001', message: scenario.invitePlanError };
        } else data = null;
        break;
      case '/rest/v1/rpc/reserve_self_serve_signup':
        data = scenario.signupReservation ?? 'reserved';
        break;
      case '/rest/v1/rpc/set_employee_active':
        if (scenario.activationPlanError) {
          status = 400; data = { code: 'P0001', message: scenario.activationPlanError };
        } else data = null;
        break;
      case '/rest/v1/check_ins': data = scenario.existingCheckIn ? [{ id: 'saved' }] : []; break;
      case '/rest/v1/rpc/claim_submission':
        if (scenario.claimPlanError) {
          status = 400; data = { code: 'P0001', message: scenario.claimPlanError };
        } else data = scenario.claim ?? true;
        break;
      case '/rest/v1/rpc/finalize_check_in':
        if (scenario.finalizeDisconnect) throw new TypeError('Test lost connection');
        if (scenario.finalizePlanError) {
          status = 400; data = { code: 'P0001', message: scenario.finalizePlanError };
        } else if (scenario.finalizeCode) {
          status = scenario.finalizeCode === 'PGRST003' ? 504 : 400;
          data = { code: scenario.finalizeCode, message: scenario.finalizeCode === 'P0001' ? 'window_closed' : 'Test failure' };
        } else data = { id: 'saved' };
        break;
      case '/rest/v1/rpc/complete_employee_invitation': data = null; break;
      case '/rest/v1/rpc/invitation_user': data = scenario.registeredUser ? user : null; break;
      case '/rest/v1/submission_attempts': status = 204; data = null; break;
      case '/rest/v1/attendance_evidence':
        if (method === 'DELETE') { status = 204; data = null; }
        else {
          data = !evidenceRead && scenario.expiredEvidence ? [{ check_in_id: requestId, photo_path: 'test/expired' }] : [];
          evidenceRead = true;
        }
        break;
      case '/rest/v1/rpc/orphaned_media': data = []; break;
      case '/storage/v1/object/attendance-evidence': data = []; break;
      default:
        assert.ok(url.pathname.startsWith('/storage/v1/object/attendance-evidence/'));
        if (scenario.uploadDisconnect) throw new TypeError('Test lost connection');
        status = scenario.uploadStatus ?? 200;
        data = status === 200 ? { Key: 'photo', Id: 'photo' } : { code: status === 409 ? 'ResourceAlreadyExists' : 'InvalidRequest', message: 'Test upload rejection' };
    }
    const headers = new Headers({ 'Content-Type': 'application/json' });
    if (url.pathname.startsWith('/auth/v1/')) {
      headers.set('X-Supabase-Api-Version', '2024-01-01');
    }
    return new Response(status === 204 ? null : JSON.stringify(data), { status, headers });
  };
  try {
    const response = await handler(new Request('https://function.example.invalid', {
      method: 'POST',
      headers: { Authorization: handler === cleanup ? 'Bearer test-only-cron-secret' : 'Bearer test-token' },
      body: JSON.stringify(input),
    }));
    return { response, data: await response.json(), calls };
  } finally {
    globalThis.fetch = fetch;
    keys.forEach((key, index) => previous[index] === undefined ? Deno.env.delete(key) : Deno.env.set(key, previous[index]!));
  }
}

const invite = { action: 'invite', employee_code: 'EMP001', email: 'employee@example.invalid', name: 'Employee', department: 'Engineering' };
const signupRequest = { email: 'first@example.invalid', captcha_token: 'test-token' };

Deno.test('owner signup only sends email after the correct challenge and reservation', async () => {
  const result = await run(signup, {}, signupRequest);
  assert.equal(result.response.status, 200);
  assert.deepEqual(result.data, { accepted: true });
  assert.deepEqual(result.calls.map(({ url }) => url.pathname), [
    '/turnstile/v0/siteverify', '/rest/v1/rpc/reserve_self_serve_signup', '/auth/v1/invite',
  ]);
  const duplicate = await run(signup, { inviteError: 'user_already_exists' }, signupRequest);
  assert.deepEqual(duplicate.data, result.data);
  const mailLimit = await run(signup, { inviteError: 'over_email_send_rate_limit' }, signupRequest);
  assert.equal(mailLimit.response.status, 429);
});

Deno.test('owner signup fails closed for invalid challenge and disabled or capped enrollment', async () => {
  const unconfigured = await run(signup, { noSignupSecret: true }, signupRequest);
  assert.equal(unconfigured.response.status, 503);
  assert.equal(unconfigured.calls.length, 0);
  for (const challenge of [
    { success: false },
    { success: true, hostname: 'wrong.example.invalid', action: 'owner_signup' },
    { success: true, hostname: 'signup.example.invalid', action: 'another_form' },
  ]) {
    const result = await run(signup, { challenge }, signupRequest);
    assert.deepEqual(result.data, { code: 'captcha_required' });
    assert.equal(result.calls.length, 1);
  }
  for (const [code, status] of [
    ['captcha_required', 400], ['signup_rate_limited', 429], ['signup_unavailable', 503],
  ] as const) {
    const result = await run(signup, { signupReservation: code }, signupRequest);
    assert.equal(result.response.status, status);
    assert.deepEqual(result.data, { code });
    assert.equal(result.calls.length, 2);
  }
});

const checkIn = () => ({
  request_id: requestId, latitude: 24, longitude: 67, accuracy: 5,
  captured_at: new Date().toISOString(), installation_id: '40000000-0000-4000-8000-000000000001',
  device_model: 'Test phone', platform: 'android',
  image: btoa(String.fromCharCode(137, 80, 78, 71, 13, 10, 26, 10, 0, 0, 0, 0)),
});

Deno.test('a full office does not send or reserve an email invitation', async () => {
  for (const invitation of [undefined, { id: 'pending', employee_code: 'EMP001', user_id: null }]) {
    const result = await run(manage, { invitation, invitePlanError: 'office_employee_limit' }, invite);
    assert.equal(result.response.status, 409);
    assert.deepEqual(result.data, { code: 'office_employee_limit' });
    assert.ok(!result.calls.some(({ method, url }) =>
      method === 'POST' && (url.pathname.endsWith('/invite') || url.pathname.endsWith('/employee_invitations'))));
  }
  const race = await run(manage, { insertPlanError: 'office_employee_limit' }, invite);
  assert.deepEqual(race.data, { code: 'office_employee_limit' });
  assert.ok(!race.calls.some(({ url }) => url.pathname.endsWith('/invite')));
  const retry = await run(manage, {}, invite);
  assert.equal(retry.response.status, 200);
  assert.equal(retry.data.email_sent, true);
});

Deno.test('an accepted email invitation retry remains idempotent at capacity', async () => {
  const result = await run(manage, {
    invitePlanError: 'office_employee_limit',
    invitation: { id: 'saved', employee_code: 'EMP001', user_id: user, accepted_at: new Date().toISOString() },
  }, invite);
  assert.equal(result.response.status, 200);
  assert.equal(result.data.email_sent, false);
  assert.ok(!result.calls.some(({ url }) => url.pathname.endsWith('/assert_office_invite_capacity')));
});

Deno.test('activation returns plan errors without erasing existing authorization errors', async () => {
  const input = { action: 'set_active', employee_code: 'EMP001', active: true };
  for (const code of ['office_employee_limit', 'office_admin_limit']) {
    const blocked = await run(manage, { activationPlanError: code }, input);
    assert.equal(blocked.response.status, 409);
    assert.deepEqual(blocked.data, { code });
  }
  const retry = await run(manage, {}, input);
  assert.equal(retry.response.status, 200);
  const protectedAdmin = await run(manage, { activationPlanError: 'last_admin' }, { ...input, active: false });
  assert.equal(protectedAdmin.response.status, 403);
  assert.deepEqual(protectedAdmin.data, { code: 'last_admin' });
});

Deno.test('inactive subscription stops upload; finalization rejection releases the lease', async () => {
  const blocked = await run(submit, { claimPlanError: 'office_subscription_inactive' }, checkIn());
  assert.equal(blocked.response.status, 403);
  assert.deepEqual(blocked.data, { code: 'office_subscription_inactive' });
  assert.ok(!blocked.calls.some(({ url }) => url.pathname.includes('/storage/')));
  const aborted = await run(submit, { finalizePlanError: 'office_subscription_inactive' }, checkIn());
  assert.equal(aborted.response.status, 403);
  assert.deepEqual(aborted.data, { code: 'office_subscription_inactive' });
  assert.ok(aborted.calls.some(({ method, url }) => method === 'DELETE' && url.pathname.endsWith('/submission_attempts')));
  const recovery = await run(submit, { claimPlanError: 'office_subscription_inactive', existingCheckIn: true }, checkIn());
  assert.equal(recovery.response.status, 200);
  assert.ok(!recovery.calls.some(({ url }) => url.pathname.endsWith('/claim_submission')));
});

for (const [code, status] of [['outside_office_area', 403], ['office_location_uncertain', 422]] as const) {
  Deno.test(`geofence: ${code} blocks uploads and is preserved at finalization`, async () => {
    const blocked = await run(submit, { claimPlanError: code }, checkIn());
    assert.equal(blocked.response.status, status);
    assert.deepEqual(blocked.data, { code });
    assert.ok(!blocked.calls.some(({ url }) => url.pathname.includes('/storage/')));
    const changed = await run(submit, { finalizePlanError: code }, checkIn());
    assert.equal(changed.response.status, status);
    assert.deepEqual(changed.data, { code });
    assert.ok(changed.calls.some(({ method, url }) => method === 'DELETE' && url.pathname.endsWith('/submission_attempts')));
  });
}

Deno.test('a missing office plan fails closed without writing an invite or uploading evidence', async () => {
  const blockedInvite = await run(manage, { invitePlanError: 'office_plan_unavailable' }, invite);
  const blockedCheckIn = await run(submit, { claimPlanError: 'office_plan_unavailable' }, checkIn());
  for (const result of [blockedInvite, blockedCheckIn]) {
    assert.equal(result.response.status, 503);
    assert.deepEqual(result.data, { code: 'office_plan_unavailable' });
    assert.ok(!result.calls.some(({ url }) => url.pathname.includes('/storage/') || url.pathname.endsWith('/invite')));
  }
});

Deno.test('retention cleanup uses stored evidence deadlines and removes only the expired batch', async () => {
  const result = await run(cleanup, { expiredEvidence: true }, {});
  assert.equal(result.response.status, 200);
  assert.deepEqual(result.data, { ok: true, removed: 1 });
  const reads = result.calls.filter(({ url, method }) =>
    url.pathname.endsWith('/attendance_evidence') && method === 'GET');
  assert.equal(reads.length, 2);
  assert.ok(reads.every(({ url }) => url.searchParams.get('expires_at')?.startsWith('lte.') && !url.searchParams.has('created_at')));
  const deleted = result.calls.find(({ url, method }) => url.pathname.endsWith('/attendance_evidence') && method === 'DELETE');
  assert.equal(deleted?.url.searchParams.get('check_in_id'), `in.(${requestId})`);
  assert.ok(result.calls.some(({ url, method }) => url.pathname === '/storage/v1/object/attendance-evidence' && method === 'DELETE'));
});

Deno.test('duplicate employee code is rejected before insertion or email delivery', async () => {
  const result = await run(manage, { duplicateCode: true }, invite);
  assert.equal(result.response.status, 409);
  assert.equal(result.data.code, 'duplicate_employee');
  assert.ok(!result.calls.some(({ method }) => method === 'POST'));
  const lookup = result.calls.find(({ url }) => url.pathname.endsWith('/memberships') && url.searchParams.has('employee_code'))!;
  assert.equal(lookup.url.searchParams.get('organization_id'), `eq.${company}`);
  assert.equal(lookup.url.searchParams.get('employee_code'), 'eq.EMP001');
});

Deno.test('membership lookup failure does not send an invitation', async () => {
  const result = await run(manage, { lookupFailure: true }, invite);
  assert.equal(result.response.status, 500);
  assert.ok(!result.calls.some(({ method }) => method === 'POST'));
});

Deno.test('existing invitation retries bypass the new-member precheck', async () => {
  const result = await run(manage, { duplicateCode: true, invitation: { id: 'existing', employee_code: 'EMP001', user_id: user } }, invite);
  assert.equal(result.response.status, 200);
  assert.ok(!result.calls.some(({ url }) => url.searchParams.has('employee_code') || url.pathname.endsWith('/invite')));
  assert.ok(result.calls.some(({ url }) => url.pathname.endsWith('/complete_employee_invitation')));
});

Deno.test('only the Auth email limit returns the public invitation limit code', async () => {
  const limited = await run(manage, { inviteError: 'over_email_send_rate_limit' }, invite);
  assert.equal(limited.response.status, 429);
  assert.deepEqual(limited.data, { code: 'invitation_rate_limited' });
  assert.ok(!limited.calls.some(({ method, url }) =>
    method === 'PATCH' || url.pathname.endsWith('/complete_employee_invitation')));

  const other = await run(manage, { inviteError: 'over_request_rate_limit' }, invite);
  assert.equal(other.response.status, 400);
  assert.deepEqual(other.data, { code: 'invitation_delivery_failed' });

  const retry = await run(manage, {
    invitation: { id: 'reserved', employee_code: 'EMP001', user_id: null },
  }, invite);
  assert.equal(retry.response.status, 200);
  assert.equal(retry.data.email_sent, true);
  assert.ok(!retry.calls.some(({ method, url }) =>
    method === 'POST' && url.pathname.endsWith('/employee_invitations')));
});

for (const [name, scenario, released] of [
  ['explicit upload rejection', { uploadStatus: 400 }, true],
  ['upload timeout', { uploadStatus: 408 }, false],
  ['upload server failure', { uploadStatus: 503 }, false],
  ['upload disconnect', { uploadDisconnect: true }, false],
  ['window rejection', { finalizeCode: 'P0001' }, true],
  ['constraint rejection', { finalizeCode: '23514' }, true],
  ['database timeout', { finalizeCode: 'PGRST003' }, false],
  ['finalization disconnect', { finalizeDisconnect: true }, false],
  ['another request owns the lease', { claim: false }, false],
  ['existing photo can be finalized', { uploadStatus: 409 }, false],
] as const) {
  Deno.test(`submission lease handling: ${name}`, async () => {
    const result = await run(submit, scenario, checkIn());
    const deletions = result.calls.filter(({ url, method }) => url.pathname.endsWith('/submission_attempts') && method === 'DELETE');
    assert.equal(deletions.length, released ? 1 : 0);
    for (const { url } of deletions) {
      assert.equal(url.searchParams.get('organization_id'), `eq.${company}`);
      assert.equal(url.searchParams.get('user_id'), `eq.${user}`);
      assert.equal(url.searchParams.get('request_id'), `eq.${requestId}`);
    }
    assert.equal(result.response.status === 200, scenario.uploadStatus === 409);
  });
}

Deno.test('multi-office clients must provide an authorized office', async () => {
  const ambiguous = await run(manage, { multipleMemberships: true }, invite);
  assert.equal(ambiguous.response.status, 409);
  assert.equal(ambiguous.data.code, 'office_required');
  const denied = await run(manage, { wrongOffice: true }, { ...invite, organization_id: company });
  assert.equal(denied.response.status, 403);
  assert.ok(!denied.calls.some(({ method }) => method === 'POST'));
});

Deno.test('registered invitees do not receive a failing Auth duplicate invitation', async () => {
  const result = await run(manage, { registeredUser: true }, { ...invite, organization_id: company });
  assert.equal(result.response.status, 200);
  assert.equal(result.data.email_sent, false);
  assert.ok(result.calls.some(({ url }) => url.pathname.endsWith('/complete_employee_invitation')));
  assert.ok(!result.calls.some(({ url }) => url.pathname.endsWith('/invite')));
});
