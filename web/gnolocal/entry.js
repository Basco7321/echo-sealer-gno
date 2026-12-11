// 폰 지갑: 브라우저 안에 열쇠를 만들어 두고 직접 서명 (Adena 가 없는 휴대폰용). 열쇠는 이 브라우저의 localStorage 에만 있음.
import { GnoWallet, GnoJSONRPCProvider } from '@gnolang/gno-js-client';
const KEY = 'echo_gno_phone_key';
const hex = (b) => Array.from(b, (x) => ('0' + x.toString(16)).slice(-2)).join('');
const unhex = (h) => new Uint8Array(h.match(/../g).map((x) => parseInt(x, 16)));
async function wallet(rpc) {
  let h = localStorage.getItem(KEY);
  if (!h) { h = hex(crypto.getRandomValues(new Uint8Array(32))); localStorage.setItem(KEY, h); }
  const w = await GnoWallet.fromPrivateKey(unhex(h));
  w.connect(await GnoJSONRPCProvider.create(rpc));
  return w;
}
globalThis.__gnoLocal = {
  has: () => !!localStorage.getItem(KEY),
  addr: async (rpc) => (await wallet(rpc)).getAddress(),
  tx: async (rpc, realm, fn, args, send) => {
    const w = await wallet(rpc);
    const funds = send ? new Map([['ugnot', parseInt(send, 10)]]) : undefined;
    return await w.callMethod(realm, fn, args, 'broadcast_tx_commit', funds, undefined, { gas_wanted: 20000000n, gas_fee: '100000ugnot' });
  },
};
