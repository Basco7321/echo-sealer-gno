extends RefCounted
# Gno.land 다리: 브라우저의 Adena 지갑과 echoshop realm(gno/echoshop)을 잇는다. 메인넷(gnoland-1) 전용, 다른 네트워크는 서명 전에 막음.
# 읽기는 RPC(vm/qeval), 쓰기는 지갑 서명(DoContract). 브라우저 일은 끝날 때까지 기다렸다가 {"ok": bool, ...} 로 돌려줌.
# 검사에서는 mock 에 함수를 넣어 체인 없이 돌림: mock.call(op, args) -> Dictionary

const C = preload("res://config.gd")

static var mock := Callable()
static var addr := ""          # 연결된 지갑 주소
static var chain := ""         # 지갑의 네트워크
static var realm_path := ""    # 설정에서 바꾼 realm 경로 (비면 C.GNO.realm)
static var ledger_path := ""   # 봉인 장부 realm 경로 (비면 C.GNO_LEDGER, 검사에서 넣음)
static var mock_phone := false # 검사: 지갑 없는 휴대폰 흉내
static var signer := ""        # 서명하는 주소 (Adena 면 addr 과 같고, 휴대폰이면 폰 열쇠 주소)
static var local := false      # 폰 열쇠로 직접 서명 중 (PC 지갑이 Delegate 로 대리 등록해 준 휴대폰)
const LOCAL_JS := "res://web/gnolocal.js.txt"   # 폰 서명 묶음 (tools/gnolocal 에서 만듦)
static var _ready := false
static var _n := 0

const JS := """
window.__gno={r:{},rpc:'',
hex:function(s){var b=new TextEncoder().encode(s),o='';for(var i=0;i<b.length;i++)o+=('0'+b[i].toString(16)).slice(-2);return o},
done:function(id,o){this.r[id]=JSON.stringify(o)},
take:function(id){var v=this.r[id]||'';if(v)delete this.r[id];return v},
fail:function(id,x){var m=String(x&&x.message||x);this.done(id,{ok:false,err:x&&x.name==='AbortError'?'TIMEOUT':m})},
connect:function(id){var s=this;(async function(){try{if(!window.adena)throw Error('NO_WALLET');
var e=await adena.AddEstablish('Echo Sealer');if(e&&e.status!=='success'&&!/ALREADY/i.test(e.type||''))throw Error(/REJECT/i.test((e.type||'')+(e.message||''))?'REJECTED':(e.message||'CONNECT_FAILED'));
var a=await adena.GetAccount();if(!a||a.status!=='success'||!a.data||!a.data.address)throw Error('GET_ACCOUNT_FAILED');
s.done(id,{ok:true,addr:a.data.address,chain:a.data.chainId||''})}catch(x){s.fail(id,x)}})()},
q:function(id,realm,expr){var s=this;(async function(){var ctl=new AbortController(),tm=setTimeout(function(){ctl.abort()},9000);try{
var r=await fetch(s.rpc+'/abci_query?path=%22vm%2Fqeval%22&data=0x'+s.hex(realm+'.'+expr),{signal:ctl.signal,cache:'no-store'});if(!r.ok)throw Error('HTTP '+r.status);
var j=await r.json();var rb=j.result&&j.result.response&&j.result.response.ResponseBase;if(!rb)throw Error('BAD_RESPONSE');
if(rb.Error){var t=JSON.stringify(rb.Error)+' '+(rb.Log||'');throw Error(/InvalidPackage|InvalidPkgPath|package not found|not available|invalid package/i.test(t)?'REALM_UNAVAILABLE':'VM_ERROR '+String(rb.Log||'').split('\\n')[0].slice(0,120))}
var v='';try{v=decodeURIComponent(escape(atob(rb.Data||''))).trim()}catch(e){}
s.done(id,{ok:true,v:v})}catch(x){s.fail(id,x)}finally{clearTimeout(tm)}})()},
bal:function(id,a){var s=this;(async function(){try{var r=await fetch(s.rpc+'/abci_query?path=%22bank%2Fbalances%2F'+a+'%22',{cache:'no-store'});if(!r.ok)throw Error('HTTP '+r.status);
var j=await r.json();var rb=j.result&&j.result.response&&j.result.response.ResponseBase;if(!rb)throw Error('BAD_RESPONSE');var m=/([0-9]+)ugnot/.exec(atob(rb.Data||''));
s.done(id,{ok:true,u:m?parseInt(m[1],10):0})}catch(x){s.fail(id,x)}})()},
local:function(id){var s=this;(async function(){try{if(!window.__gnoLocal)throw Error('NO_WALLET');s.done(id,{ok:true,addr:await __gnoLocal.addr(s.rpc)})}catch(x){s.fail(id,x)}})()},
tx:function(id,addr,realm,fn,args,send,local){var s=this;(async function(){try{
if(local){if(!window.__gnoLocal)throw Error('NO_WALLET');try{await __gnoLocal.tx(s.rpc,realm,fn,args,send)}catch(e){throw Error((String(e&&e.log||'')+' '+String(e&&e.message||e)).slice(0,900))}s.done(id,{ok:true});return}
if(!window.adena||!addr)throw Error('NO_WALLET');
var e=await adena.AddEstablish('Echo Sealer');if(e&&e.status!=='success'&&!/ALREADY/i.test(e.type||''))throw Error(/REJECT/i.test((e.type||'')+(e.message||''))?'REJECTED':(e.message||'CONNECT_FAILED'));
var ac=await adena.GetAccount();if(ac&&ac.data&&ac.data.address&&ac.data.address!==addr)throw Error('ACCOUNT_CHANGED');
var r=await adena.DoContract({messages:[{type:'/vm.m_call',value:{caller:addr,send:send,pkg_path:realm,func:fn,args:args}}],gasFee:100000,gasWanted:20000000});
if(!r||r.status!=='success')throw Error(r&&/REJECT/i.test((r.type||'')+(r.message||''))?'REJECTED':(r&&(r.message||r.type))||'TX_FAILED');
s.done(id,{ok:true})}catch(x){s.fail(id,x)}})()},
price:function(id){var s=this;(async function(){try{var r=await fetch('https://api.coingecko.com/api/v3/simple/price?ids=gno-land&vs_currencies=usd&include_24hr_change=true',{cache:'no-store'});if(!r.ok)throw Error('HTTP '+r.status);
var j=await r.json();var g=j['gno-land'];if(!g)throw Error('NO_PRICE');s.done(id,{ok:true,usd:g.usd,chg:g.usd_24h_change||0})}catch(x){s.fail(id,x)}})()}};
"""


static func on_web() -> bool:
	return OS.has_feature("web")


static func realm() -> String:
	return realm_path if realm_path != "" else str(C.GNO.realm)


static func ledger() -> String:   # 봉인 장부 realm (gno/sealledger). 비면 봉인 기록·첫 번째 봉인사 기능을 숨김
	return ledger_path if ledger_path != "" else str(C.GNO_LEDGER)


static func ledger_ready() -> bool:   # 봉인을 기록할 수 있나: 장부가 있고 Adena 지갑이 이어져 있음 (폰 열쇠는 주소가 따로라 뺌)
	return ledger() != "" and addr != "" and not local and has_wallet()


static func species_id(sp: String) -> String:   # 장부의 종 id = 그림 id (그림 id 가 갈기사자와 같은 레갈리온만 따로). species.gno 와 같아야 함
	return "regalion" if sp == "레갈리온" else str(C.SPECIES_ART.get(sp, {}).get("id", ""))


# 그 종의 첫 번째 봉인사 주소 ("" = 아직 없음, 못 읽으면 {"ok": false})
static func first_sealer(tree: SceneTree, sp: String) -> Dictionary:
	var r: Dictionary = await query(tree, "FirstSealer(%s)" % q(species_id(sp)), ledger())
	if r.get("ok", false):
		r["addr"] = str(value(str(r.v))).get_slice(" ", 0)
	return r


# 봉인 기록 한 번 (서명 1회). 기록 전에 주인이 없던 종이 내 주소로 바뀌었으면 first = true
static func record_seal(tree: SceneTree, sp: String, lv: int, place: String) -> Dictionary:
	var id := species_id(sp)
	if id == "":
		return {"ok": false, "err": "unknown species"}
	var tag := RegEx.new()
	tag.compile("^[a-z0-9_]{1,32}$")   # 장부가 받는 장소 id 꼴 (아니면 빈칸으로)
	var before: Dictionary = await first_sealer(tree, sp)
	var r: Dictionary = await tx(tree, "Seal", [id, lv, place if tag.search(place) else ""], "", ledger())
	if not r.get("ok", false):
		return r
	var after: Dictionary = await first_sealer(tree, sp)
	r["first"] = before.get("ok", false) and str(before.get("addr", "")) == "" and str(after.get("addr", "")) == addr
	return r


static func usable() -> bool:   # 지갑 기능을 쓸 수 있는 환경인가 (브라우저이거나 검사 중)
	return mock.is_valid() or on_web()


static func can_sign() -> bool:   # 지금 서명할 수 있나: Adena 가 있거나, 대리로 등록된 폰 열쇠가 있음
	return has_wallet() or (local and addr != "")


static func gnot(u: int) -> String:   # ugnot → "1.25 GNOT"
	return "%s GNOT" % ("%.2f" % (u / 1000000.0)).rstrip("0").rstrip(".")


static func has_wallet() -> bool:   # 이 브라우저에 Adena 가 있나 (휴대폰에는 없음 → 폰 지갑을 PC에서 대리 등록)
	if mock.is_valid():
		return not mock_phone
	return on_web() and bool(JavaScriptBridge.eval("!!window.adena", true))


# PC 브라우저인데 itch 게임 칸(iframe) 안이라 Adena 가 안 보이는 경우 (12/9 사용자: 첫 화면·그노 상인에서 연결 실패)
# 지갑 확장은 보통 맨 위 창에만 붙음 → 게임 주소를 새 탭으로 열면 거기서는 보임
static func framed_pc() -> bool:
	if mock.is_valid() or not on_web() or OS.has_feature("web_android") or OS.has_feature("web_ios"):
		return false
	return not has_wallet() and bool(JavaScriptBridge.eval("window.top!==window", true))


static func open_top() -> void:   # 누른 직후라 팝업 막기에 안 걸림 (브라우저가 몇 초간 '사용자 동작'으로 봄)
	JavaScriptBridge.eval("window.open(location.href,'_blank')", true)


static func on_phone() -> bool:
	if mock.is_valid():
		return mock_phone
	return OS.has_feature("web_android") or OS.has_feature("web_ios")


const NO_EXT_TEXT := "이 브라우저에는 Adena 지갑 확장이 없어요. PC 크롬에 Adena(adena.app)를 설치하고 새로고침한 뒤 다시 눌러 주세요."
const FRAME_TEXT := "itch 화면 안에서는 Adena 지갑이 안 보여요. 새 탭에서 게임을 열었으니 그 탭에서 '지갑 연결하기'를 눌러 주세요. (새 탭이 안 뜨면 팝업 허용)"


# 휴대폰: 이 브라우저의 폰 열쇠 주소 (없으면 만듦)
static func phone_addr(tree: SceneTree) -> Dictionary:
	return await _op(tree, "local", [])


# 휴대폰: 내 폰 열쇠를 대리로 등록해 둔 본 계정을 체인에서 찾음. 찾으면 그 계정으로 이어지고 폰 열쇠로 서명함
static func phone_lookup(tree: SceneTree) -> Dictionary:
	var p: Dictionary = await phone_addr(tree)
	if not p.get("ok", false):
		return p
	var r: Dictionary = await query(tree, "MainOf(%s)" % q(str(p.addr)))
	if not r.get("ok", false):
		return r
	var a = value(str(r.v))
	if not (a is String) or a == "":
		return {"ok": false, "err": "NOT_LINKED"}
	addr = a
	signer = str(p.addr)
	local = true
	chain = str(C.GNO.chain)
	return {"ok": true, "addr": a}


static func balance(tree: SceneTree, a: String) -> int:   # 지갑의 GNOT (ugnot). 못 읽으면 0
	var r: Dictionary = await _op(tree, "bal", [a])
	return int(r.get("u", 0)) if r.get("ok", false) else 0


# 왜 못 쓰는지 사람이 읽을 말로 (쓸 수 있으면 "")
static func why_not() -> String:
	if mock.is_valid():
		return ""
	if not on_web():
		return "지갑 연결은 웹 브라우저(PC 크롬 + Adena 지갑)에서만 됩니다."
	if realm() == "" and not has_wallet():   # 휴대폰 잇기는 realm 이 있어야 함
		return "이 브라우저에는 Adena 지갑이 없어요. 휴대폰 잇기는 상점 realm 이 메인넷에 열린 뒤에 됩니다. (지갑 없이도 게임은 끝까지 됩니다)"
	if realm() == "":
		return "상점 realm이 아직 메인넷에 열리지 않았습니다. (배포 뒤 경로를 넣으면 켜집니다)"
	return ""


static func err_text(e: String) -> String:
	if e == "IN_FRAME":
		return FRAME_TEXT
	if e == "NO_WALLET":
		return "Adena 지갑이 없거나 이 브라우저에서 쓸 수 없습니다."
	if e == "NOT_LINKED":
		return "아직 이어지지 않았어요. PC 창구의 '휴대폰 잇기'에 위 주소를 넣고 서명한 뒤 다시 눌러 주세요."
	if e.contains("invalid phone"):
		return "휴대폰 지갑 주소가 맞지 않아요. 휴대폰 창구에 뜬 주소를 그대로 넣어 주세요."
	if e.contains("exactly the listing"):
		return "값이 맞지 않아요. 보드를 새로 고친 뒤 다시 해 주세요. (차감 없음)"
	if e == "ACCOUNT_CHANGED":
		return "Adena에서 고른 계정이 게임에 이어진 계정(%s)과 달라요. Adena 계정을 되돌리거나, 게임을 새로 고친 뒤 다시 이어 주세요. (차감 없음)" % (addr.left(8) + "…" + addr.right(4))
	if e == "REJECTED":
		return "지갑에서 취소했습니다. (차감 없음)"
	if e == "MAINNET":
		return "메인넷은 지원하지 않습니다. 지갑 네트워크를 테스트넷으로 바꿔 주세요."
	if e == "CHAIN":
		return "지갑 네트워크를 %s(으)로 바꿔 주세요." % C.GNO.chain
	if e == "REALM_UNAVAILABLE" or e == "NO_REALM":
		return "그노장터는 gno.land 심사(GPAS)가 끝나면 열려요. 조금만 기다려 주세요. (지갑 없이도 게임은 끝까지 됩니다)"
	if e == "TIMEOUT":
		return "응답이 없습니다. 잠시 뒤 다시 해 주세요."
	if e.contains("own listing"):
		return "내가 올린 물건은 살 수 없어요."
	if e.contains("listing not found"):
		return "이미 팔렸거나 거둔 물건이에요."
	if e.contains("too many open"):
		return "한 번에 10개까지만 올릴 수 있어요."
	if e.contains("invalid listing"):
		return "올릴 수 없는 물건이거나 수량·값이 맞지 않아요."
	if e.contains("insufficient"):
		return "GNOT이 모자랍니다. (차감 없음)"
	if e.contains("already attended"):
		return "오늘은 이미 출석했습니다."
	if e.contains("limit reached"):
		return "이 지갑으로는 더 살 수 없습니다."
	if e.contains("one record per block"):
		return "방금 기록했어요. 잠시 뒤 다시 해 주세요."
	if e.contains("unknown species"):
		return "봉인 장부에 없는 에코예요."
	if e.contains("record limit"):
		return "이 지갑으로는 더 기록할 수 없어요."
	return "실패: " + e.left(80)


static func _op(tree: SceneTree, op: String, args: Array) -> Dictionary:
	if mock.is_valid():
		return mock.call(op, args)
	if not on_web():
		return {"ok": false, "err": "NO_WALLET"}
	if not _ready:
		JavaScriptBridge.eval(JS, true)
		JavaScriptBridge.eval("__gno.rpc=%s" % JSON.stringify(str(C.GNO.rpc)), true)
		if not bool(JavaScriptBridge.eval("!!window.adena", true)) and FileAccess.file_exists(LOCAL_JS):   # Adena 가 없는 브라우저: 폰 서명 묶음을 넣음
			JavaScriptBridge.eval(FileAccess.get_file_as_string(LOCAL_JS), true)
		_ready = true
	_n += 1
	var id := "g%d" % _n
	var js_args := [JSON.stringify(id)]
	for a in args:
		js_args.append(JSON.stringify(a))
	JavaScriptBridge.eval("__gno.%s(%s)" % [op, ",".join(js_args)], true)
	for i in 600:   # 지갑 승인은 사람이 누르는 것이라 넉넉히 (2분)
		await tree.create_timer(0.2).timeout
		var got := str(JavaScriptBridge.eval("__gno.take(%s)" % JSON.stringify(id), true))
		if got != "" and got != "null":
			var d = JSON.parse_string(got)
			return d if d is Dictionary else {"ok": false, "err": "BAD_RESULT"}
	return {"ok": false, "err": "TIMEOUT"}


static func connect_wallet(tree: SceneTree) -> Dictionary:
	var r: Dictionary = await _op(tree, "connect", [])
	if r.get("ok", false):
		addr = str(r.addr)
		signer = addr
		local = false
		chain = str(r.get("chain", ""))
	return r


# 읽기: 식 하나 (예: 'BalanceOf("g1…")'). 결과 v 는 '(123 int)' 꼴 그대로
# at: 다른 realm (봉인 장부는 ledger()). 비면 상점 realm
static func query(tree: SceneTree, expr: String, at := "") -> Dictionary:
	var rp := at if at != "" else realm()
	if rp == "" and not mock.is_valid():
		return {"ok": false, "err": "NO_REALM"}
	return await _op(tree, "q", [rp, expr])


# 쓰기: 지갑이 서명 창을 띄움
static func tx(tree: SceneTree, fn: String, args := [], send := "", at := "") -> Dictionary:
	var rp := at if at != "" else realm()
	if addr == "":
		return {"ok": false, "err": "NO_WALLET"}
	if chain != "" and chain != str(C.GNO.chain) and not mock.is_valid():
		return {"ok": false, "err": "CHAIN"}
	if rp == "" and not mock.is_valid():
		return {"ok": false, "err": "NO_REALM"}
	return await _op(tree, "tx", [signer if signer != "" else addr, rp, fn, args.map(func(a): return str(a)), send, local])


static func price(tree: SceneTree) -> Dictionary:   # GNOT 시세 (공개 시세 API, 지갑 없이도 됨)
	return await _op(tree, "price", [])


static func q(s: String) -> String:   # 문자열 인자 따옴표
	return JSON.stringify(s)


# '(123 int)' → 123, '("abc" string)' → "abc", '(true bool)' → true
static func value(v: String):
	var re := RegEx.new()
	re.compile("^\\((.*) (int|int64|bool|string)\\)$")
	var mt := re.search(v.strip_edges())
	if mt == null:
		return null
	match mt.get_string(2):
		"bool": return mt.get_string(1) == "true"
		"string": return JSON.parse_string(mt.get_string(1))
	return int(mt.get_string(1))


# 저장을 체인에 올릴 글자로: 압축 + base64. 너무 크면 ""
static func pack_save(d: Dictionary) -> String:
	var raw := var_to_bytes(d).compress(FileAccess.COMPRESSION_ZSTD)
	var s := "z1:%d:" % var_to_bytes(d).size() + Marshalls.raw_to_base64(raw)
	return s if s.length() <= int(C.GNO.max_save) else ""


static func unpack_save(s: String) -> Dictionary:
	var parts := s.split(":", true, 2)
	if parts.size() != 3 or parts[0] != "z1" or not parts[1].is_valid_int():
		return {}
	var raw := Marshalls.base64_to_raw(parts[2]).decompress(int(parts[1]), FileAccess.COMPRESSION_ZSTD)
	var d = bytes_to_var(raw) if not raw.is_empty() else null   # bytes_to_var: 객체는 풀지 않음(안전)
	return d if d is Dictionary else {}
