import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

function getCorsHeaders(origin: string | null = null) {
  const allowedOrigins = new Set([
    'https://sonderbauvorhaben-untertage.de',
    'https://www.sonderbauvorhaben-untertage.de',
    'http://localhost:5500',
    'http://127.0.0.1:5500'
  ]);
  return {
    'Access-Control-Allow-Origin': origin && allowedOrigins.has(origin)
      ? origin
      : 'https://sonderbauvorhaben-untertage.de',
    'Vary': 'Origin',
    'Access-Control-Allow-Headers': 'authorization, content-type',
    'Access-Control-Allow-Methods': 'POST, OPTIONS'
  };
}

async function getClientKey(request: Request, username: string) {
  const forwardedFor = request.headers.get('x-forwarded-for') || 'unknown';
  const clientIp = forwardedFor.split(',')[0].trim();
  const rawKey = `${clientIp}:${username.toLowerCase()}`;
  const digest = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(rawKey));
  return Array.from(new Uint8Array(digest)).map(value => value.toString(16).padStart(2, '0')).join('');
}

function json(body: Record<string, unknown>, status = 200, origin: string | null = null) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...getCorsHeaders(origin), 'Content-Type': 'application/json' }
  });
}

function technicalEmail(username: string) {
  const encodedUsername = btoa(unescape(encodeURIComponent(username)))
    .replace(/\+/g, '-')
    .replace(/\//g, '_')
    .replace(/=+$/, '');
  return `member-${encodedUsername}@sonderbauvorhaben-untertage.netlify.app`;
}

Deno.serve(async (request) => {
  const requestOrigin = request.headers.get('origin');
  if (request.method === 'OPTIONS') return new Response('ok', { headers: getCorsHeaders(requestOrigin) });
  if (request.method !== 'POST') return json({ error: 'Nur POST ist erlaubt.' }, 405, requestOrigin);

  const supabaseUrl = Deno.env.get('SUPABASE_URL');
  const serviceRoleKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
  if (!supabaseUrl || !serviceRoleKey) return json({ error: 'Server ist nicht konfiguriert.' }, 500, requestOrigin);

  let requestBody: {
    action?: string;
    username?: string;
    password?: string;
    displayName?: string;
    members?: Array<{ username?: string; password?: string; displayName?: string; role?: string }>;
  };
  try {
    requestBody = await request.json();
  } catch {
    return json({ error: 'Ungültiger JSON-Body.' }, 400, requestOrigin);
  }

  const adminClient = createClient(supabaseUrl, serviceRoleKey);
  if (requestBody.action === 'register') {
    const username = (requestBody.username || '').trim();
    const password = requestBody.password || '';
    const displayName = requestBody.displayName || username;
    if (!username || username.length > 80) return json({ error: 'Benutzername muss zwischen 1 und 80 Zeichen enthalten.' }, 400, requestOrigin);
    if (password.length < 6) return json({ error: 'Passwort muss mindestens 6 Zeichen enthalten.' }, 400, requestOrigin);
    const rateKey = await getClientKey(request, username);
    const { data: attemptAllowed, error: rateLimitError } = await adminClient.rpc('consume_registration_attempt', {
      rate_key_input: rateKey,
      window_minutes: 10,
      max_attempts: 5
    });
    if (rateLimitError) return json({ error: 'Registrierung ist vorübergehend nicht verfügbar.' }, 503, requestOrigin);
    if (!attemptAllowed) return json({ error: 'Zu viele Registrierungsversuche. Bitte später erneut versuchen.' }, 429, requestOrigin);

    const email = technicalEmail(username);
    try {
      const result = await adminClient.auth.admin.createUser({
        email,
        password,
        email_confirm: true,
        user_metadata: { username, display_name: displayName }
      });
      if (result.error || !result.data.user) return json({ error: result.error?.message || 'Konto konnte nicht erstellt werden.' }, 400, requestOrigin);
      return json({ user: result.data.user }, 200, requestOrigin);
    } catch (error) {
      return json({ error: error instanceof Error ? error.message : 'Unbekannter Registrierungsfehler.' }, 500, requestOrigin);
    }
  }

  const authorization = request.headers.get('Authorization');
  if (!authorization?.startsWith('Bearer ')) return json({ error: 'Anmeldung erforderlich.' }, 401, requestOrigin);

  const accessToken = authorization.slice('Bearer '.length);
  const { data: authData, error: authError } = await adminClient.auth.getUser(accessToken);
  if (authError || !authData.user) return json({ error: 'Ungültige Anmeldung.' }, 401, requestOrigin);

  const { data: adminProfile, error: profileError } = await adminClient
    .from('profiles')
    .select('role')
    .eq('id', authData.user.id)
    .maybeSingle();
  if (profileError || adminProfile?.role !== 'admin') return json({ error: 'Nur der Hauptadmin darf migrieren.' }, 403, requestOrigin);

  const members = requestBody.members || [];
  if (members.length > 100) return json({ error: 'Maximal 100 Mitglieder pro Lauf.' }, 400, requestOrigin);

  const { data: existingUsers, error: listError } = await adminClient.auth.admin.listUsers({ page: 1, perPage: 1000 });
  if (listError) return json({ error: listError.message }, 500, requestOrigin);
  const existingByEmail = new Map((existingUsers.users || []).map(user => [user.email, user]));

  let created = 0;
  let updated = 0;
  const errors: string[] = [];
  const allowedRoles = new Set(['admin2', 'ordentlich', 'foerder', 'neu']);

  for (const member of members) {
    const username = (member.username || '').trim();
    const password = member.password || '';
    const role = allowedRoles.has(member.role || '') ? member.role! : 'neu';
    if (username.length < 1 || username.length > 80 || password.length < 6) {
      errors.push(`${username || '(ohne Benutzername)'}: Benutzername oder Passwort ungültig`);
      continue;
    }

    const email = technicalEmail(username);
    let user = existingByEmail.get(email);
    if (!user) {
      const result = await adminClient.auth.admin.createUser({
        email,
        password,
        email_confirm: true,
        user_metadata: { username, display_name: member.displayName || username }
      });
      if (result.error || !result.data.user) {
        errors.push(`${username}: ${result.error?.message || 'Konto konnte nicht erstellt werden'}`);
        continue;
      }
      user = result.data.user;
      existingByEmail.set(email, user);
      created++;
    }

    const { error: upsertError } = await adminClient.from('profiles').upsert({
      id: user.id,
      username,
      display_name: member.displayName || username,
      role
    }, { onConflict: 'id' });
    if (upsertError) errors.push(`${username}: Profil konnte nicht gespeichert werden`);
    else if (existingUsers.users.some(existing => existing.id === user!.id)) updated++;
  }

  return json({ created, updated, errors }, 200, requestOrigin);
});
