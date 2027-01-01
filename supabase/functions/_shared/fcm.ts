import type { PushMessage } from './backend.ts';
import { signJwt } from './jwt.ts';
import type { Env } from './providers.ts';

const TOKEN_URL = 'https://oauth2.googleapis.com/token';

const bodies = {
  ko: {
    join_request: (actor: string) => actor + ' 님이 가입을 신청했어요. 모임방에서 확인해 보세요.',
    join_approved: () => '방장이 가입 신청을 승인했어요. 이제 메이트와 함께 집중해 보세요.',
  },
  en: {
    join_request: (actor: string) => actor + ' asked to join. Open the group to answer.',
    join_approved: () => 'Your request to join was approved. Time to focus together.',
  },
};

/** Firebase 서비스 계정으로 알림을 보낸다. */
export class Fcm {
  readonly #accessToken: string;
  readonly #projectId: string;

  private constructor(accessToken: string, projectId: string) {
    this.#accessToken = accessToken;
    this.#projectId = projectId;
  }

  static async connect(env: Env): Promise<Fcm> {
    const raw = env('FIREBASE_SERVICE_ACCOUNT_KEY')?.trim();
    if (!raw) throw new Error('FIREBASE_SERVICE_ACCOUNT_KEY 미설정');
    let account: { client_email: string; project_id: string };
    let assertion: string;
    try {
      const { private_key, ...rest } = JSON.parse(raw);
      account = rest;
      const now = Math.floor(Date.now() / 1000);
      assertion = await signJwt({ alg: 'RS256' }, {
        iss: account.client_email,
        scope: 'https://www.googleapis.com/auth/firebase.messaging',
        aud: TOKEN_URL,
        iat: now,
        exp: now + 3600,
      }, private_key);
    } catch {
      // JSON 오류 문구에는 키의 일부가 섞일 수 있어 원래 오류를 남기지 않는다.
      throw new Error('FIREBASE_SERVICE_ACCOUNT_KEY 형식이 잘못됨');
    }
    const response = await fetch(TOKEN_URL, {
      method: 'POST',
      body: new URLSearchParams({
        grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer',
        assertion,
      }),
      signal: AbortSignal.timeout(8000),
    });
    if (!response.ok) throw new Error('fcm: 로그인 실패 ' + response.status);
    return new Fcm((await response.json()).access_token, account.project_id);
  }

  /** 'gone'은 앱을 지웠거나 토큰이 바뀌어 다시는 받을 수 없는 기기다. */
  async send(message: PushMessage): Promise<'sent' | 'gone'> {
    const response = await fetch(
      'https://fcm.googleapis.com/v1/projects/' + this.#projectId + '/messages:send',
      {
        method: 'POST',
        headers: {
          Authorization: 'Bearer ' + this.#accessToken,
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({
          message: {
            token: message.token,
            notification: {
              title: message.groupName,
              body: bodies[message.locale][message.kind](message.actorName),
            },
            // 앱은 recipient가 지금 로그인한 사람일 때만 띄우고 연다.
            data: {
              kind: message.kind,
              groupId: message.groupId,
              recipient: message.recipient,
            },
            android: { priority: 'HIGH', notification: { channel_id: 'group_channel' } },
            apns: { payload: { aps: { sound: 'default', 'thread-id': message.groupId } } },
          },
        }),
        signal: AbortSignal.timeout(8000),
      },
    );
    if (response.ok) return 'sent';
    const error = await response.json().then((body) => body.error, () => undefined);
    const code = error?.details?.find((item: { errorCode?: string }) => item.errorCode)?.errorCode;
    // 400은 우리가 보낸 글이 틀렸을 때도 오므로 기기를 지우지 않는다.
    if (code === 'UNREGISTERED') return 'gone';
    throw new Error('fcm: ' + response.status + ' ' + (code ?? error?.status ?? ''));
  }
}
