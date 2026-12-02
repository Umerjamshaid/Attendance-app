window.addEventListener('DOMContentLoaded', () => {
  const config = window.attendanceSignup;
  const form = document.querySelector('form');
  const status = document.querySelector('#status');
  const button = form.querySelector('button');
  if (!config || !/^https:\/\/[a-z0-9]+\.supabase\.co$/.test(config.projectUrl) ||
      !config.publishableKey?.startsWith('sb_publishable_') ||
      !config.turnstileSiteKey || !window.turnstile) return;

  let token = '';
  let submitting = false;
  let submitted = false;
  function updateToken(next) {
    token = next;
    button.disabled = !token || submitting;
  }

  const challenge = window.turnstile.render('#challenge', {
    sitekey: config.turnstileSiteKey,
    action: 'owner_signup',
    size: 'flexible',
    callback: updateToken,
    'expired-callback': () => updateToken(''),
    'error-callback': () => {
      updateToken('');
      status.textContent = 'Could not load the security check. Reload this page to try again.';
    },
  });
  form.hidden = false;
  status.textContent = '';

  form.addEventListener('submit', async (event) => {
    event.preventDefault();
    if (submitting || submitted || !token) return;
    submitting = true;
    button.disabled = true;
    status.textContent = 'Requesting a confirmation email...';
    try {
      const response = await fetch(`${config.projectUrl}/functions/v1/request-owner-signup`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', apikey: config.publishableKey },
        body: JSON.stringify({ email: form.elements.email.value.trim(), captcha_token: token }),
        signal: AbortSignal.timeout(20000),
      });
      if (response.ok && (await response.json()).accepted === true) {
        submitted = true;
        form.reset();
        form.hidden = true;
        status.textContent = 'Check your email for a confirmation link. Already have an account? Sign in from the app.';
      } else if (response.status === 429) {
        status.textContent = 'Too many email requests. Wait a while before trying again.';
      } else if (response.status === 400) {
        status.textContent = 'Check your email address and complete the security check again.';
      } else {
        status.textContent = 'Registration is unavailable right now. Try again later.';
      }
    } catch {
      status.textContent = 'Could not confirm the request. Check your inbox before trying again.';
    } finally {
      submitting = false;
      updateToken('');
      if (!submitted) window.turnstile.reset(challenge);
    }
  });
});
