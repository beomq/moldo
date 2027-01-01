import { Backend } from './backend.ts';
import { Fcm } from './fcm.ts';
import { type Env, exchangeAppleCode, type Provider, ProviderError, revoke } from './providers.ts';

const identityOf: Record<Provider, string> = { naver: 'custom:naver', apple: 'apple' };

/** 로그인 직후 앱이 부른다. 탈퇴할 때 연결을 끊을 수 있도록 토큰을 보관한다. */
export function linkProvider(request: Request, env: Env): Promise<Response> {
  return handle(request, async (accessToken) => {
    const backend = new Backend(env);
    const user = await backend.caller(accessToken);
    if (user === null || user === 'gone') return reply(401, { error: 'not_authenticated' });

    const { provider, credential } = await request.json().catch(() => ({}));
    if (
      (provider !== 'naver' && provider !== 'apple') ||
      typeof credential !== 'string' || !credential || credential.length > 4096
    ) {
      return reply(400, { error: 'invalid_request' });
    }
    if (!user.providers.includes(identityOf[provider as Provider])) {
      return reply(403, { error: 'provider_not_linked' });
    }
    const token = provider === 'apple' ? await exchangeAppleCode(credential, env) : credential;
    await backend.saveToken(user.id, provider, token);
    return reply(200, { linked: provider });
  });
}

/** 네이버, 애플 연결을 끊고 계정을 지운다. */
export function deleteAccount(request: Request, env: Env): Promise<Response> {
  return handle(request, async (accessToken) => {
    const backend = new Backend(env);
    const user = await backend.caller(accessToken);
    if (user === null) return reply(401, { error: 'not_authenticated' });
    // 앞선 요청이 계정을 지웠지만 앱이 응답을 못 받고 다시 부른 경우다.
    if (user === 'gone') return reply(200, { deleted: true, revoked: [], failed: [] });

    const revoked: Provider[] = [];
    const failed: Provider[] = [];
    for (const { provider, token } of await backend.tokens(user.id)) {
      try {
        await revoke(provider, token, env);
        revoked.push(provider);
      } catch (error) {
        // 일시적인 장애면 계정을 남겨 두고 다시 시도하게 한다. 다시 해도 풀리지 않는
        // 설정 문제로 탈퇴까지 막지는 않되, 기록을 남긴다.
        if (!(error instanceof ProviderError) || error.retryable) throw error;
        console.error('연결 해제 실패, 탈퇴는 계속함:', error.message);
        failed.push(provider);
      }
    }
    await backend.deleteUser(accessToken);
    return reply(200, { deleted: true, revoked, failed });
  });
}

/**
 * 기다리는 알림을 모두 보낸다. 앱이 가입 신청이나 승인을 마친 뒤 부른다.
 * 누가 불렀는지와 상관없는 일이라, 무엇을 누구에게 보냈는지는 답하지 않는다.
 */
export function sendPush(request: Request, env: Env): Promise<Response> {
  return handle(request, async (accessToken) => {
    const backend = new Backend(env);
    const user = await backend.caller(accessToken);
    if (user === null || user === 'gone') return reply(401, { error: 'not_authenticated' });

    // 보낼 수 없는 상태에서 알림을 집으면 잃어버리므로 FCM에 먼저 로그인한다.
    const fcm = await Fcm.connect(env);
    await Promise.all((await backend.claimPushNotices()).map(async (message) => {
      try {
        if (await fcm.send(message) === 'gone') await backend.removePushDevice(message.token);
      } catch (error) {
        // 한 기기의 실패로 다른 기기의 알림까지 멈추지 않는다.
        console.error('알림 전송 실패:', error instanceof Error ? error.message : 'unknown');
      }
    }));
    return reply(200, { done: true });
  });
}

async function handle(
  request: Request,
  action: (accessToken: string) => Promise<Response>,
): Promise<Response> {
  if (request.method !== 'POST') return reply(405, { error: 'method_not_allowed' });
  const accessToken = request.headers.get('Authorization')?.match(/^Bearer (.+)$/)?.[1];
  if (!accessToken) return reply(401, { error: 'not_authenticated' });
  try {
    return await action(accessToken);
  } catch (error) {
    console.error(error instanceof Error ? error.message : 'unknown');
    if (error instanceof ProviderError && !error.retryable) {
      return reply(422, { error: 'provider_rejected' });
    }
    return reply(503, { error: 'temporarily_unavailable' });
  }
}

function reply(status: number, body: unknown): Response {
  return Response.json(body, { status });
}
