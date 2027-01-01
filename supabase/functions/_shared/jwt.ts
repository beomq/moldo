const algorithms = {
  ES256: { name: 'ECDSA', namedCurve: 'P-256', hash: 'SHA-256' },
  RS256: { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' },
};

/** PEM 개인 키로 서명한 JWT를 만든다. 키 형식이 틀리면 예외를 던진다. */
export async function signJwt(
  header: { alg: keyof typeof algorithms; kid?: string },
  claims: Record<string, string | number>,
  pem: string,
): Promise<string> {
  const algorithm = algorithms[header.alg];
  // 대시보드에 붙여 넣으면 줄바꿈이 사라지거나 \n 글자로 들어올 수 있다.
  const der = pem.replace(/\\n/g, '').replace(/-----[^-]+-----/g, '').replace(/\s/g, '');
  const key = await crypto.subtle.importKey(
    'pkcs8',
    Uint8Array.from(atob(der), (c) => c.charCodeAt(0)),
    algorithm,
    false,
    ['sign'],
  );
  const body = [header, claims]
    .map((part) => base64Url(new TextEncoder().encode(JSON.stringify(part)))).join('.');
  const signature = await crypto.subtle.sign(algorithm, key, new TextEncoder().encode(body));
  return body + '.' + base64Url(new Uint8Array(signature));
}

function base64Url(bytes: Uint8Array): string {
  return btoa(String.fromCharCode(...bytes))
    .replaceAll('+', '-').replaceAll('/', '_').replaceAll('=', '');
}
