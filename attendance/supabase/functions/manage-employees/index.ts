import { actor, handle, ApiError, planLimitError } from '../_shared/server.ts';
import { text } from '../_shared/validation.ts';

/** Invites employees or changes active access after verifying the company admin. */
async function manageEmployees(req: Request, input: Record<string, unknown>) {
  const { db, user, membership } = await actor(req, true, input.organization_id);
  const code = text(input.employee_code, 32, /^[A-Z0-9_-]{1,32}$/);
  if (input.action === 'set_active') {
    if (typeof input.active !== 'boolean') throw new ApiError(400, 'invalid_input');
    const { error } = await db.rpc('set_employee_active', { p_actor: user.id, p_organization: membership.organization_id, p_code: code, p_active: input.active });
    if (error) throw planLimitError(error) ?? new ApiError(403, error.message.includes('last_admin') ? 'last_admin' : 'forbidden');
    return { ok: true };
  }
  if (input.action !== 'invite') throw new ApiError(400, 'invalid_input');
  const email = text(input.email, 100, /^[^@\s]+@[^@\s]+\.[^@\s]+$/).toLowerCase();
  const name = text(input.name, 100);
  const department = text(input.department, 100);
  const { data: existing, error: invitationError } = await db.from('employee_invitations').select('*').eq('organization_id', membership.organization_id).eq('email', email).maybeSingle();
  if (invitationError) throw invitationError;
  let invitation = existing;
  if (invitation && invitation.employee_code !== code) throw new ApiError(409, 'duplicate_employee');
  if (!invitation) {
    const { data: member, error: memberError } = await db.from('memberships').select('user_id').eq('organization_id', membership.organization_id).eq('employee_code', code).maybeSingle();
    if (memberError) throw memberError;
    if (member) throw new ApiError(409, 'duplicate_employee');
  }
  if (!invitation?.accepted_at) {
    const { error } = await db.rpc('assert_office_invite_capacity', { p_organization: membership.organization_id });
    if (error) throw error;
  }
  if (!invitation) {
    const { data, error } = await db.from('employee_invitations').insert({ organization_id: membership.organization_id, invited_by: user.id, email, name, employee_code: code, department }).select().single();
    if (error) throw planLimitError(error) ?? new ApiError(409, 'duplicate_employee');
    invitation = data;
  }
  let userId = invitation.user_id as string | null;
  let emailSent = false;
  if (!userId) {
    const { data: registered, error: lookupError } = await db.rpc('invitation_user', { p_email: email });
    if (lookupError) throw lookupError;
    userId = registered;
    if (!userId) {
      const { data, error } = await db.auth.admin.inviteUserByEmail(email, { redirectTo: 'workcheck://auth/callback', data: { password_set: false } });
      if (error?.code === 'over_email_send_rate_limit') {
        throw new ApiError(429, 'invitation_rate_limited');
      }
      if (error || !data.user) throw new ApiError(400, 'invitation_delivery_failed');
      userId = data.user.id;
      emailSent = true;
    }
    const { error: saveError } = await db.from('employee_invitations').update({ user_id: userId }).eq('id', invitation.id);
    if (saveError) throw saveError;
  }
  const { error } = await db.rpc('complete_employee_invitation', { p_actor: user.id, p_invitation: invitation.id, p_user: userId });
  if (error) throw error;
  return { ok: true, email_sent: emailSent };
}

Deno.serve(handle(manageEmployees));
