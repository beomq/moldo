// 네이버, 애플과의 로그인 연결을 다룬다. 비밀키는 Edge Function 환경 변수로만 받는다.

import { signJwt } from './jwt.ts';

export type Provider = 'naver' | 'apple';
export type Env = (name: string) => string | undefined;

const NAVER_CLIENT_ID = 'GGT_TctusqSx12k3K_kM';
const APPLE_CLIENT_ID = 'com.beomseok.moldo';
const APPLE_TEAM_ID = 'Q4E6NKD9VN';
const APPLE_ISSUER = 'https://appleid.apple.com';

/** retryable이 true면 잠시 뒤 다시 하면 될 수 있는 실패다. */
export class ProviderError extends Error {
  readonly retryable: boolean;
  constructor(message: string, retryable: boolean) {
    super(message);
    this.retryable = retryable;
  }
}

/** 로그인 연결을 끊는다. 이미 끊긴 토큰도 두 제공자 모두 성공으로 답한다. */
export async function revoke(provider: Provider, token: string, env: Env): Promise<void> {
  if (provider === 'naver') {
    await postForm('naver', 'https://nid.naver.com/oauth2/revoke', {
      client_id: NAVER_CLIENT_ID,
      client_secret: required(env, 'NAVER_CLIENT_SECRET'),
      token,
      token_type_hint: 'refresh_token',
    });
    return;
  }
  await postForm('apple', APPLE_ISSUER + '/auth/revoke', {
    client_id: APPLE_CLIENT_ID,
    client_secret: await appleClientSecret(env),
    token,
    token_type_hint: 'refresh_token',
  });
}

/** 앱이 로그인 때 받은 일회용 코드를 연결 해제에 쓸 수 있는 토큰으로 바꾼다. */
export async function exchangeAppleCode(code: string, env: Env): Promise<string> {
  const response = await postForm('apple', APPLE_ISSUER + '/auth/token', {
    client_id: APPLE_CLIENT_ID,
    client_secret: await appleClientSecret(env),
    code,
    grant_type: 'authorization_code',
  });
  const token = (await response.json()).refresh_token;
  if (typeof token !== 'string' || !token) {
    throw new ProviderError('apple: refresh_token 없음', false);
  }
  return token;
}

/** 애플은 개인 키로 서명한 짧은 JWT를 client_secret으로 받는다. */
export async function appleClientSecret(env: Env, now = Date.now()): Promise<string> {
  const keyId = required(env, 'APPLE_KEY_ID');
  const pem = required(env, 'APPLE_PRIVATE_KEY');
  const issuedAt = Math.floor(now / 1000);
  try {
    return await signJwt({ alg: 'ES256', kid: keyId }, {
      iss: APPLE_TEAM_ID,
      iat: issuedAt,
      exp: issuedAt + 300,
      aud: APPLE_ISSUER,
      sub: APPLE_CLIENT_ID,
    }, pem);
  } catch {
    throw new ProviderError('APPLE_PRIVATE_KEY 형식이 잘못됨', false);
  }
}

function required(env: Env, name: string): string {
  const value = env(name)?.trim();
  if (!value) throw new ProviderError(name + ' 미설정', false);
  return value;
}

async function postForm(
  provider: Provider,
  url: string,
  fields: Record<string, string>,
): Promise<Response> {
  let response: Response;
  try {
    response = await fetch(url, {
      method: 'POST',
      body: new URLSearchParams(fields),
      signal: AbortSignal.timeout(8000),
    });
  } catch {
    throw new ProviderError(provider + ': 연결 실패', true);
  }
  if (response.ok) return response;
  const error = await response.json().then((body) => body.error, () => undefined);
  // 토큰이나 키가 로그에 섞이지 않도록 상태와 오류 코드만 남긴다.
  throw new ProviderError(
    provider + ': ' + response.status + ' ' + (error ?? ''),
    response.status === 429 || response.status >= 500,
  );
}
