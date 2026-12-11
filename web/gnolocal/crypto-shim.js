// 브라우저용 대역: 라이브러리가 node 의 crypto 에서 쓰는 것만
export default { randomFillSync: (a) => globalThis.crypto.getRandomValues(a), randomBytes: (n) => globalThis.crypto.getRandomValues(new Uint8Array(n)) };
export const randomBytes = (n) => globalThis.crypto.getRandomValues(new Uint8Array(n));
