import type { Env, Provider } from './providers.ts';

export interface User {
  id: string;
  providers: string[];
}

/** 'gone'은 토큰은 멀쩡하지만 계정이 이미 지워진 경우다. */
export type Caller = User | 'gone' | null;

/** 기기 하나에 보낼 알림 하나. claim_push_notices가 만든다. */
export interface PushMessage {
  token: string;
  locale: 'ko' | 'en';
  kind: 'join_request' | 'join_approved';
  recipient: string;
  groupId: string;
  groupName: string;
  actorName: string;
}

/** 호출한 사용자의 권한과 서버 권한을 나눠서 Supabase에 요청한다. */
export class Backend {
  readonly #url: string;
  readonly #key: string;

  constructor(env: Env) {
    this.#url = env('SUPABASE_URL') ?? '';
    this.#key = env('SUPABASE_SERVICE_ROLE_KEY') ?? '';
    if (!this.#url || !this.#key) throw new Error('Supabase 환경 변수 없음');
  }

  async caller(accessToken: string): Promise<Caller> {
    const response = await fetch(this.#url + '/auth/v1/user', {
      headers: { apikey: this.#key, Authorization: 'Bearer ' + accessToken },
    });
    const body = await response.json();
    if (response.ok) {
      const identities: { provider: string }[] = body.identities ?? [];
      return { id: body.id, providers: identities.map((item) => item.provider) };
    }
    if (body.error_code === 'user_not_found') return 'gone';
    if (response.status >= 500) throw new Error('사용자 확인 실패: ' + response.status);
    return null;
  }

  saveToken(uid: string, provider: Provider, token: string): Promise<unknown> {
    return this.#rpc('save_provider_token', this.#key, {
      p_uid: uid,
      p_provider: provider,
      p_token: token,
    });
  }

  async tokens(uid: string): Promise<{ provider: Provider; token: string }[]> {
    return await this.#rpc('get_provider_tokens', this.#key, { p_uid: uid }) as {
      provider: Provider;
      token: string;
    }[];
  }

  /** 본인 권한으로 지운다. 모임 위임과 데이터 삭제는 DB가 함께 처리한다. */
  deleteUser(accessToken: string): Promise<unknown> {
    return this.#rpc('delete_my_account', accessToken, {});
  }

  /** 아직 보내지 않은 알림을 집는다. 집은 알림은 다시 나오지 않는다. */
  async claimPushNotices(): Promise<PushMessage[]> {
    return await this.#rpc('claim_push_notices', this.#key, {}) as PushMessage[];
  }

  removePushDevice(token: string): Promise<unknown> {
    return this.#rpc('remove_push_device', this.#key, { p_token: token });
  }

  async #rpc(name: string, bearer: string, args: Record<string, string>): Promise<unknown> {
    const response = await fetch(this.#url + '/rest/v1/rpc/' + name, {
      method: 'POST',
      headers: {
        apikey: this.#key,
        'Content-Type': 'application/json',
        // 새 형식의 비밀키(sb_secret_)는 JWT가 아니라서 apikey로만 보낸다.
        ...(bearer.startsWith('sb_') ? {} : { Authorization: 'Bearer ' + bearer }),
      },
      body: JSON.stringify(args),
    });
    const text = await response.text();
    if (!response.ok) throw new Error(name + ' 실패: ' + response.status);
    return text ? JSON.parse(text) : null;
  }
}
