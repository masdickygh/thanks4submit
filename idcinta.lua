-- JESTHUB:MAIN -- baris ini WAJIB jadi baris pertama persis seperti ini: dipakai loader.lua
-- untuk menolak mengeksekusi halaman error/mirror yang salah. Jangan dipindah atau diubah.
--[[
  JestHUB - IndoCamp (Delta, mobile)
  Gabungan Fish Autopilot v4 + Maze Navigator + tab Profil, dengan role
  (Free/Premium/Owner) yang diperiksa dari whitelist jarak jauh sebelum GUI dibangun.
  Logika fitur lama (mancing, labirin, jual, dsb.) TIDAK diubah; yang ditambah
  hanya branding, tab Profil, dan gerbang role di sekitar modul Labirin.
  Tab Hunting (ESP, aim assist, prioritas bidik, crosshair) ditambahkan: khusus Premium/Owner.
  Tab Diving (ESP, auto collect, auto napas; auto favorit/jual terkunci untuk Basic/Free).
  Tab Misc ditambahkan (sebelum Profil): sub-menu Graphic (Low Graphic) dan Name Tag (dipindah dari Profil).
  STATUS: perubahan role Free dan Hide Tag BELUM dikompilasi maupun diuji.
  Role disimpan di Firebase (jesthubRoles); Owner mengelolanya lewat tab Owner Only > Add Role.
  Username di daftar Blacklist di-kick. Role Free (tidak terdaftar di daftar mana pun) hanya mendapat Auto Pancing, ditambah pengaturan Tag (Hide Tag / Hide Other's Tag).
]]

-- Seluruh hub dibungkus satu fungsi supaya bisa dibangun ulang saat role berubah, tanpa execute ulang.
-- knownList = daftar role yang baru dibaca (nil saat execute pertama).
local function runHub(knownList)
local Players = game:GetService("Players")
local UIS = game:GetService("UserInputService")
local lp = Players.LocalPlayer
local env = (getgenv and getgenv()) or _G

-- Tanpa console sama sekali: print/warn dibayangi jadi no-op di sini. Karena
-- Luau mencari variabel secara leksikal, SETIAP pemanggilan print(...)/warn(...)
-- di bawah ini (termasuk di dalam fungsi bersarang manapun) ikut terbayangi dan
-- diam, tanpa perlu mengubah satu per satu baris logging yang sudah ada.
-- Ini TIDAK mengubah logika apa pun -- print/warn yang ada sebelumnya memang
-- cuma untuk diagnosa, bukan bagian dari alur program.
local print, warn = function() end, function() end

-- tutup hub atau script terpisah yang masih berjalan
if env.JestHubCleanup then pcall(env.JestHubCleanup) end
if env.CipowHubCleanup then pcall(env.CipowHubCleanup) end -- nama lama, jaga kompatibilitas kalau masih tertinggal
if env.FishAutoCleanup then pcall(env.FishAutoCleanup) end
if env.MazeNavCleanup then pcall(env.MazeNavCleanup) end
if env.HuntCleanup then pcall(env.HuntCleanup) end
if env.JestTagCleanup then pcall(env.JestTagCleanup) end
if env.JestGfxCleanup then pcall(env.JestGfxCleanup) end
if env.JestDiveCleanup then pcall(env.JestDiveCleanup) end
if env.RitmadaStop then pcall(env.RitmadaStop) end -- script Diving terpisah
if env.RitmadaHunt and env.RitmadaHunt.unload then pcall(env.RitmadaHunt.unload) end -- script Hunting terpisah versi lama

-- ===================================================================
-- PENYAMARAN STRING (BUKAN enkripsi asli): nama brand, url logo, dan url
-- whitelist disimpan sebagai kode byte supaya tidak langsung kebaca lewat
-- Ctrl+F/grep di file sumber ini. Ini mempersulit rebrand/klaim asal-asalan,
-- TAPI tidak melindungi dari siapa pun yang mau menjalankan file ini dan
-- membaca nilai `AUTHOR_WATERMARK`/`LOGO_URL` saat runtime.
-- Perlindungan sungguhan terhadap decoder/pencuri source tetap butuh
-- di-compile atau di-obfuscate ulang di luar sini (lihat catatan status
-- di akhir balasan untuk apa yang BISA dan TIDAK BISA saya jamin).
-- ===================================================================
local function unveil(bytes)
	local chars = table.create(#bytes)
	for i = 1, #bytes do chars[i] = string.char(bytes[i]) end
	return table.concat(chars)
end
local AUTHOR_WATERMARK = unveil({74,101,115,116,72,85,66})
local LOGO_URL = unveil({104,116,116,112,115,58,47,47,114,97,119,46,103,105,116,104,117,98,117,115,101,114,99,111,110,116,101,110,116,46,99,111,109,47,109,97,115,100,105,99,107,121,103,104,47,109,97,115,100,105,99,107,121,103,104,46,103,105,116,104,117,98,46,105,111,47,114,101,102,115,47,104,101,97,100,115,47,109,97,105,110,47,112,114,111,111,102,47,108,111,103,111,115,97,121,97,46,112,110,103})
-- URL Firebase Realtime Database untuk tag sesama pengguna, contoh bentuk:
-- "https://NAMA-PROJECT-default-rtdb.REGION.firebasedatabase.app". Kosong = fitur tag mati.
local PRESENCE_URL = "https://nametagidcscript-default-rtdb.asia-southeast1.firebasedatabase.app"
-- Web API Key proyek Firebase yang sama (Project settings > General). Dipakai untuk login
-- admin di sub-tab Add Role. Kosong = sub-tab Add Role belum aktif; pembacaan role tetap jalan.
local FIREBASE_API_KEY = "AIzaSyA09HOe24UxuerYhXBn-yUIEdjIQUnX2EE"
local BRAND = { title = "JestHUB", subtitle = "IndoCamp Hub v12.17a" } -- naikkan versi tiap kali script diubah

-- ===================================================================
-- ROLE / LISENSI: role dibaca dari Firebase (jesthubRoles) SEBELUM GUI dibangun,
-- jadi fitur yang terkunci untuk role Free tidak pernah sempat dibuat
-- sama sekali (bukan cuma disembunyikan di tampilan).
-- ===================================================================
local Role = { tier = "Free", ready = false, source = "default" }
do
	local requestFn = (syn and syn.request) or (http and http.request) or request or http_request
		or (fluxus and fluxus.request) or (krnl and krnl.request)
	local function viaRequest(url, headers)
		local ok, res = pcall(requestFn, { Url = url, Method = "GET", Headers = headers })
		if ok and res and res.Body and (res.StatusCode == nil or res.StatusCode == 200) then return res.Body end
		return nil, ok and ("status " .. tostring(res and res.StatusCode)) or tostring(res)
	end
	local function viaHttpGet(url)
		local ok, body = pcall(function() return game:HttpGet(url, true) end)
		if ok then return body end
		return nil, tostring(body)
	end
	local ROLES_URL = (string.gsub(PRESENCE_URL, "/+$", "")) .. "/jesthubRoles.json"
	local SOURCES = { function() return viaHttpGet(ROLES_URL) end }
	if requestFn then
		table.insert(SOURCES, 1, function() return viaRequest(ROLES_URL, { ["Cache-Control"] = "no-cache" }) end)
	end

	local VALID = { Owner = true, Premium = true, Basic = true, Blacklist = true }
	-- Bentuk data: { "username_huruf_kecil": "Owner" | "Premium" | "Basic" | "Blacklist" }
	local function parse(body)
		local ok, data = pcall(function() return game:GetService("HttpService"):JSONDecode(body) end)
		if not ok or type(data) ~= "table" then return nil, "database role kosong atau tidak terbaca" end
		local list = {}
		for name, tier in pairs(data) do
			if type(name) == "string" and VALID[tier] then
				local low = string.lower(name)
				if list[low] ~= "Blacklist" then list[low] = tier end
			end
		end
		-- database kosong dianggap gagal, supaya Blacklist tidak lolos sebagai Free
		if not next(list) then return nil, "database role belum diisi" end
		return list
	end
	local function tierIn(list, name)
		return list[string.lower(name)]
	end
	local STAGGER, ROUND = 3, 20 -- jalur berikutnya dimulai tiap 3 dtk; satu putaran paling lama 20 dtk
	local function fetchList()
		local list, lastError, pending, nextSource, nextAt = nil, nil, 0, 1, 0
		local started = os.clock()
		repeat
			if SOURCES[nextSource] and (pending == 0 or os.clock() >= nextAt) then
				local source = SOURCES[nextSource]
				nextSource, nextAt, pending = nextSource + 1, os.clock() + STAGGER, pending + 1
				task.spawn(function()
					local body, err = source()
					if body then
						local parsed, parseError = parse(body)
						list, lastError = list or parsed, parseError or lastError
					else
						lastError = err
					end
					pending -= 1
				end)
			end
			if not list then task.wait(0.1) end
		until list or (not SOURCES[nextSource] and pending == 0) or os.clock() - started >= ROUND
		return list, lastError or "tidak ada balasan"
	end

	local function notify(text)
		pcall(function()
			game:GetService("StarterGui"):SetCore("SendNotification", { Title = "JestHUB", Text = text, Duration = 8 })
		end)
	end
	-- Tanpa whitelist tidak ada role: dicoba terus sampai terbaca. Execute ulang membatalkan penantian lama.
	local token = {}
	env.JestHubBoot = token
	local list, err = knownList, nil
	task.spawn(function()
		task.wait(5)
		if not list and env.JestHubBoot == token then notify("Masih memeriksa whitelist...") end
	end)
	while not list do
		list, err = fetchList()
		if env.JestHubBoot ~= token then return end
		if not list then
			notify("Whitelist gagal: " .. string.sub(err, 1, 80) .. ". Mencoba lagi...")
			task.wait(3)
			if env.JestHubBoot ~= token then return end
		end
	end

	Role.tier = tierIn(list, lp.Name) or "Free"
	Role.ready, Role.source, Role.list = true, "remote", list
	-- role pemain lain (untuk tag). nil = tidak terdaftar.
	function Role.tierOf(name)
		return tierIn(Role.list, name) or "Free"
	end
	local ROLE_CHECK_SECS = 5 -- jeda periksa role; perubahan diterapkan dalam kira-kira jeda ini
	local refreshedAt = -1e9
	function Role.refresh()
		if os.clock() - refreshedAt < ROLE_CHECK_SECS then return end
		refreshedAt = os.clock()
		local fresh = fetchList()
		if fresh then Role.list = fresh end
	end
	function Role.reload() -- dipakai setelah Owner mengubah role, tanpa jeda
		local fresh = fetchList()
		if fresh then Role.list = fresh end
	end
	-- Player:Kick() adalah API server; kalau tidak bereaksi di executor, teleport ulang dicoba.
	function Role.kick()
		if env.JestHubCleanup then pcall(env.JestHubCleanup) end
		pcall(function() lp:Kick("JestHUB: Mau ngapain? 😹") end)
		task.wait(0.2)
		pcall(function() game:GetService("TeleportService"):Teleport(game.PlaceId, lp) end)
	end
	Role.notify = notify
	if Role.tier ~= "Blacklist" then
		task.spawn(function() -- periksa ulang role sendiri selama bermain
			while env.JestHubBoot == token do
				task.wait(ROLE_CHECK_SECS)
				if env.JestHubBoot ~= token then break end
				Role.refresh()
				local now = Role.tierOf(lp.Name)
				if now == "Blacklist" then
					Role.kick()
					break
				elseif now ~= Role.tier and Role.onChange then
					Role.onChange(now) -- dipasang di akhir script, setelah GUI jadi
				end
			end
		end)
	end
	print("[JestHub] " .. AUTHOR_WATERMARK)
	print(("[JestHub] role %s: %s (%s)"):format(lp.Name, Role.tier, Role.source))
end
env.JestHubRole = Role

-- Blacklist: kick lalu hentikan script sebelum GUI atau fitur apa pun dibangun.
if Role.tier == "Blacklist" then
	Role.kick()
	return
end

-- Free (tidak terdaftar di whitelist) mendapat batasan fitur yang sama dengan Basic.
Role.limited = Role.tier == "Basic" or Role.tier == "Free"

-- ===================================================================
-- TEMA DAN KOMPONEN GUI
-- ===================================================================
local Theme = {
	bg = Color3.fromRGB(14, 15, 21),
	headerBg = Color3.fromRGB(20, 21, 29),
	yellow = Color3.fromRGB(255, 200, 46),
	yellowDeep = Color3.fromRGB(240, 176, 24),
	yellowSoft = Color3.fromRGB(54, 45, 22),
	white = Color3.fromRGB(24, 26, 35), -- permukaan kartu
	cream = Color3.fromRGB(34, 37, 49), -- baris di dalam kartu
	line = Color3.fromRGB(58, 62, 80),
	text = Color3.fromRGB(240, 237, 228),
	textMuted = Color3.fromRGB(152, 155, 174),
	off = Color3.fromRGB(66, 70, 88),
	danger = Color3.fromRGB(255, 96, 92),
	dangerSoft = Color3.fromRGB(62, 30, 36),
	snow = Color3.fromRGB(255, 255, 255),
	onAccent = Color3.fromRGB(36, 27, 4), -- teks di atas warna emas
	-- warna khusus minimap
	mapBg = Color3.fromRGB(255, 252, 240),
	mapWall = Color3.fromRGB(120, 92, 20),
	mapPath = Color3.fromRGB(34, 112, 235),
	mapVisited = Color3.fromRGB(255, 196, 0),
	mapDoor = Color3.fromRGB(120, 70, 220),
	mapPlayer = Color3.fromRGB(230, 80, 0),
}

local UI = { theme = Theme, alive = true }
local hubConnections = {}
local function hubConnect(sig, fn)
	local c = sig:Connect(fn)
	hubConnections[#hubConnections + 1] = c
	return c
end

-- ===================================================================
-- ANTI KICK AFK (aktif otomatis saat script dijalankan, tanpa tombol)
-- Roblox mengeluarkan pemain yang diam ~20 menit. Player.Idled menyala saat pemain diam; VirtualUser
-- mengirim input palsu sehingga penghitung diam di klien di-reset. Ada pengulang cadangan tiap 5 menit
-- bila Idled tidak menyala di executor. Berhenti sendiri saat hub ditutup.
-- ===================================================================
do
	local VirtualUser
	pcall(function() VirtualUser = game:GetService("VirtualUser") end)
	local function antiAfkPing()
		if not VirtualUser then return end
		pcall(function()
			VirtualUser:CaptureController()
			VirtualUser:ClickButton2(Vector2.new(0, 0))
		end)
	end
	hubConnect(lp.Idled, antiAfkPing)
	task.spawn(function()
		while UI.alive do
			task.wait(300)
			if UI.alive then antiAfkPing() end
		end
	end)
end

local function make(class, props, parent)
	local i = Instance.new(class)
	for k, v in pairs(props) do i[k] = v end
	i.Parent = parent
	return i
end
local function corner(inst, r)
	return make("UICorner", { CornerRadius = UDim.new(0, r or 10) }, inst)
end
local function stroke(inst, color, thickness)
	return make("UIStroke", {
		Color = color or Theme.line, Thickness = thickness or 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	}, inst)
end
local function padding(inst, x, y)
	make("UIPadding", {
		PaddingLeft = UDim.new(0, x), PaddingRight = UDim.new(0, x), PaddingTop = UDim.new(0, y), PaddingBottom = UDim.new(0, y),
	}, inst)
end
UI.make, UI.corner, UI.stroke, UI.padding = make, corner, stroke, padding

-- ----- animasi bersama -----
local FX = {}
UI.fx = FX
do
	local TweenService
	pcall(function() TweenService = game:GetService("TweenService") end)
	-- repeats ~= 0 berarti animasi hiasan berulang; kalau tween tidak tersedia, dilewati saja
	function FX.tween(inst, secs, props, style, direction, repeats, reverses)
		local ok = TweenService and pcall(function()
			TweenService:Create(inst, TweenInfo.new(secs, style or Enum.EasingStyle.Quint,
				direction or Enum.EasingDirection.Out, repeats or 0, reverses or false), props):Play()
		end)
		if not ok and (repeats or 0) == 0 then
			for k, v in pairs(props) do inst[k] = v end
		end
	end
	function FX.pop(inst, from, secs)
		local scale = inst:FindFirstChildOfClass("UIScale") or make("UIScale", {}, inst)
		scale.Scale = from or 0.6
		FX.tween(scale, secs or 0.35, { Scale = 1 }, Enum.EasingStyle.Back)
		return scale
	end
	local function sequence(a, b)
		return ColorSequence.new({
			ColorSequenceKeypoint.new(0, a), ColorSequenceKeypoint.new(0.5, b), ColorSequenceKeypoint.new(1, a),
		})
	end
	-- garis tepi dengan kilau yang berputar
	function FX.spinStroke(uiStroke, a, b, secs)
		uiStroke.Color = Color3.new(1, 1, 1)
		local gradient = make("UIGradient", { Color = sequence(a, b) }, uiStroke)
		FX.tween(gradient, secs or 3, { Rotation = 360 }, Enum.EasingStyle.Linear, nil, -1)
	end
	-- kilau yang menyapu teks atau bidang
	function FX.shimmer(inst, a, b, secs)
		local gradient = make("UIGradient", { Color = sequence(a, b), Offset = Vector2.new(-1, 0) }, inst)
		FX.tween(gradient, secs or 2.2, { Offset = Vector2.new(1, 0) }, Enum.EasingStyle.Linear, nil, -1)
	end
	-- cincin yang berdenyut keluar dari sebuah lingkaran
	function FX.halo(parent, color, radius, secs, grow)
		local ring = make("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1, BorderSizePixel = 0,
		}, parent)
		corner(ring, radius)
		local line = stroke(ring, color, 2)
		FX.tween(ring, secs or 1.5, { Size = UDim2.fromScale(grow or 1.45, grow or 1.45) }, Enum.EasingStyle.Quad, nil, -1)
		FX.tween(line, secs or 1.5, { Transparency = 1 }, Enum.EasingStyle.Quad, nil, -1)
	end
	-- efek sorot, tekan, dan riak. Lapisan terpisah, jadi warna asli tombol tidak pernah ditimpa.
	function FX.interactive(btn, radius)
		btn.AutoButtonColor = false
		btn.ClipsDescendants = true
		local sheen = make("Frame", {
			Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 1,
			BorderSizePixel = 0, ZIndex = 8,
		}, btn)
		corner(sheen, radius or 8)
		local function glow(value) FX.tween(sheen, 0.18, { BackgroundTransparency = value }) end
		btn.MouseEnter:Connect(function() glow(0.9) end)
		btn.MouseLeave:Connect(function() glow(1) end)
		btn.InputBegan:Connect(function(input)
			local kind = input.UserInputType
			if kind ~= Enum.UserInputType.Touch and kind ~= Enum.UserInputType.MouseButton1 then return end
			glow(0.86)
			pcall(function()
				local at = input.Position
				local ripple = make("Frame", {
					AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(0, 0), ZIndex = 9,
					Position = UDim2.fromOffset(at.X - btn.AbsolutePosition.X, at.Y - btn.AbsolutePosition.Y),
					BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.65, BorderSizePixel = 0,
				}, btn)
				corner(ripple, 200)
				local reach = math.max(btn.AbsoluteSize.X, 40) * 1.6
				FX.tween(ripple, 0.45, { Size = UDim2.fromOffset(reach, reach), BackgroundTransparency = 1 })
				task.spawn(function() task.wait(0.5); ripple:Destroy() end)
			end)
		end)
		btn.InputEnded:Connect(function(input)
			local kind = input.UserInputType
			if kind == Enum.UserInputType.Touch or kind == Enum.UserInputType.MouseButton1 then glow(1) end
		end)
	end
end
UI.tween = FX.tween

local gui = Instance.new("ScreenGui")
gui.Name = "JestHubGui"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 999
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
do
	local ok = pcall(function() gui.Parent = (gethui and gethui()) or game:GetService("CoreGui") end)
	if not ok or not gui.Parent then gui.Parent = lp:WaitForChild("PlayerGui") end
end
UI.gui = gui

local function viewport()
	local cam = workspace.CurrentCamera
	local v = cam and cam.ViewportSize
	if v and v.X > 0 then return v.X, v.Y end
	return 800, 400
end

-- onTap dipanggil bila ditekan tanpa digeser
local function makeDraggable(handle, target, onTap)
	local dragInput, dragStart, startPos, moved
	hubConnect(handle.InputBegan, function(input)
		local t = input.UserInputType
		if t == Enum.UserInputType.Touch or t == Enum.UserInputType.MouseButton1 then
			dragInput, dragStart, startPos, moved = input, input.Position, target.Position, false
		end
	end)
	hubConnect(UIS.InputChanged, function(input)
		if not dragInput then return end
		local mouse = dragInput.UserInputType == Enum.UserInputType.MouseButton1
			and input.UserInputType == Enum.UserInputType.MouseMovement
		if input == dragInput or mouse then
			local d = input.Position - dragStart
			if math.abs(d.X) + math.abs(d.Y) > 8 then moved = true end
			if moved then
				local vw, vh = viewport()
				local x = math.clamp(startPos.X.Offset + d.X, 0, math.max(0, vw - 60))
				local y = math.clamp(startPos.Y.Offset + d.Y, 0, math.max(0, vh - 40))
				target.Position = UDim2.fromOffset(x, y)
			end
		end
	end)
	hubConnect(UIS.InputEnded, function(input)
		if dragInput and (input == dragInput or (dragInput.UserInputType == Enum.UserInputType.MouseButton1
			and input.UserInputType == Enum.UserInputType.MouseButton1)) then
			dragInput = nil
			if not moved and onTap then pcall(onTap) end
		end
	end)
end

local function label(parent, props)
	local base = {
		BackgroundTransparency = 1, Font = Enum.Font.GothamMedium, TextSize = 12, TextColor3 = Theme.text,
		TextXAlignment = Enum.TextXAlignment.Left, TextWrapped = true,
	}
	for k, v in pairs(props) do base[k] = v end
	return make("TextLabel", base, parent)
end
local function button(parent, text, size, kind)
	local bg, fg = Theme.yellow, Theme.onAccent
	if kind == "soft" then bg, fg = Theme.yellowSoft, Theme.text
	elseif kind == "plain" then bg, fg = Theme.white, Theme.text
	elseif kind == "danger" then bg, fg = Theme.dangerSoft, Theme.danger end
	local b = make("TextButton", {
		Size = size, BackgroundColor3 = bg, TextColor3 = fg, Text = text, TextSize = 13, Font = Enum.Font.GothamBold,
		BorderSizePixel = 0, TextWrapped = true,
	}, parent)
	corner(b, 8)
	if kind == "plain" or kind == "soft" then stroke(b) end
	FX.interactive(b, 8)
	return b
end
UI.label, UI.rawButton = label, button

-- ----- jendela utama -----
local window = make("Frame", {
	Size = UDim2.fromOffset(320, 330), Position = UDim2.fromOffset(8, 56), BackgroundColor3 = Theme.bg,
	BorderSizePixel = 0, Active = true, ClipsDescendants = true, ZIndex = 20,
}, gui)
corner(window, 14)
FX.spinStroke(stroke(window, Theme.yellowDeep, 2), Color3.fromRGB(120, 82, 8), Color3.fromRGB(255, 226, 130), 4)
local windowScale = make("UIScale", { Scale = 1 }, window)

local header = make("Frame", {
	Size = UDim2.new(1, 0, 0, 46), BackgroundColor3 = Theme.headerBg, BorderSizePixel = 0, Active = true,
}, window)
corner(header, 14)
make("Frame", { Position = UDim2.new(0, 0, 1, -14), Size = UDim2.new(1, 0, 0, 14), BackgroundColor3 = Theme.headerBg, BorderSizePixel = 0 }, header)
FX.shimmer(make("Frame", {
	Position = UDim2.new(0, 0, 1, -2), Size = UDim2.new(1, 0, 0, 2), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0,
}, header), Color3.fromRGB(80, 56, 8), Color3.fromRGB(255, 220, 110), 2.4)
local logo = label(header, {
	Position = UDim2.fromOffset(10, 8), Size = UDim2.fromOffset(30, 30), Text = "🎣", TextSize = 18,
	BackgroundTransparency = 0, BackgroundColor3 = Theme.cream, TextXAlignment = Enum.TextXAlignment.Center,
})
corner(logo, 15)
logo.ClipsDescendants = false -- badge logo di bawah ini sengaja menjorok sedikit keluar lingkaran
-- ===== logo brand (gambar remote); kalau executor tidak mendukung writefile/
-- getcustomasset, atau unduhan gagal, chip ini tetap transparan (tanpa gambar)
-- dan tidak mengganggu apa pun yang sudah ada =====
local function loadRemoteImage(target, url)
	task.spawn(function()
		pcall(function()
			if not (writefile and isfile and getcustomasset) then
				error("executor tidak mendukung writefile/getcustomasset")
			end
			local path = "jesthub_logo.png"
			if not isfile(path) then
				local body
				local fn = (syn and syn.request) or (http and http.request) or request or http_request
				if fn then
					local ok, res = pcall(fn, { Url = url, Method = "GET" })
					body = ok and res and res.Body or nil
				elseif game.HttpGet then
					local ok, b = pcall(function() return game:HttpGet(url, true) end)
					body = ok and b or nil
				end
				if not body or #body == 0 then error("gagal mengunduh logo") end
				writefile(path, body)
			end
			target.Image = getcustomasset(path)
		end)
	end)
end
-- badge logo brand: lencana kecil bulat di pojok kanan-bawah lingkaran ikon tab,
-- BUKAN elemen header terpisah -- jadi tidak ada lagi dua ikon yang berebut
-- tempat di sebelah tombol minimize. Lingkaran ikon tab (logo di atas) tetap
-- berfungsi sama persis (ikonnya masih berganti 🎣/🧭/👤 sesuai tab aktif).
local logoChip = make("ImageLabel", {
	Position = UDim2.fromOffset(18, 18), Size = UDim2.fromOffset(16, 16), AnchorPoint = Vector2.new(0, 0),
	BackgroundColor3 = Theme.headerBg, Image = "", ScaleType = Enum.ScaleType.Fit, ZIndex = 2,
}, logo)
corner(logoChip, 8)
stroke(logoChip, Theme.yellowDeep, 1)
loadRemoteImage(logoChip, LOGO_URL)
FX.shimmer(label(header, {
	Position = UDim2.fromOffset(48, 6), Size = UDim2.new(1, -154, 0, 18), Text = BRAND.title, TextSize = 14,
	Font = Enum.Font.GothamBlack, TextTruncate = Enum.TextTruncate.AtEnd, TextWrapped = false, TextColor3 = Theme.snow,
}), Theme.yellow, Theme.snow, 2.8)
local badge = label(header, {
	Position = UDim2.fromOffset(48, 24), Size = UDim2.new(1, -154, 0, 15), Text = BRAND.subtitle, TextSize = 11, TextColor3 = Theme.textMuted,
	TextTruncate = Enum.TextTruncate.AtEnd, TextWrapped = false,
})
local function headerButton(text, fromRight, bg, fg)
	local b = make("TextButton", {
		Position = UDim2.new(1, -fromRight, 0, 9), Size = UDim2.fromOffset(28, 28), BackgroundColor3 = bg,
		TextColor3 = fg, Text = text, TextSize = 14, Font = Enum.Font.GothamBold, BorderSizePixel = 0,
	}, header)
	corner(b, 8)
	FX.interactive(b, 8)
	return b
end
local minBtn = headerButton("—", 100, Theme.cream, Theme.text)
local maxBtn = headerButton("□", 68, Theme.cream, Theme.text)
local closeBtn = headerButton("X", 36, Theme.danger, Theme.snow)

-- bar tab ringkas: tab lain hanya ikon, tab aktif melebar menampilkan namanya
local tabBar = make("Frame", {
	Position = UDim2.fromOffset(8, 52), Size = UDim2.new(1, -16, 0, 34), BackgroundColor3 = Theme.headerBg, BorderSizePixel = 0,
}, window)
corner(tabBar, 17)
stroke(tabBar)
padding(tabBar, 3, 3)
local TAB_ACTIVE_WEIGHT = 2.6 -- lebar tab aktif dibanding tab ikon
local tabIndicator = make("Frame", {
	Size = UDim2.new(0, 0, 1, 0), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, ZIndex = 1,
}, tabBar)
corner(tabIndicator, 14)
make("UIGradient", { Color = ColorSequence.new(Color3.fromRGB(255, 222, 96), Color3.fromRGB(240, 168, 20)), Rotation = 90 }, tabIndicator)

local bubble = make("TextButton", {
	Size = UDim2.fromOffset(50, 50), Position = UDim2.fromOffset(8, 56), BackgroundColor3 = Theme.headerBg, Text = "🎣",
	TextSize = 24, Font = Enum.Font.GothamBold, TextColor3 = Theme.text, BorderSizePixel = 0, Visible = false, ZIndex = 30,
}, gui)
corner(bubble, 25)
FX.spinStroke(stroke(bubble, Theme.yellow, 3), Color3.fromRGB(140, 96, 8), Color3.fromRGB(255, 236, 160), 2.2)
FX.halo(bubble, Theme.yellow, 25, 1.7)
local bubbleLogo = make("ImageLabel", {
	Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Image = "", ScaleType = Enum.ScaleType.Fit, ZIndex = 31,
}, bubble)
corner(bubbleLogo, 25)
loadRemoteImage(bubbleLogo, LOGO_URL)

local pages, activePage, tabCount = {}, nil, 0
local maximized, restorePos, pendingPos = false, nil, nil
local userW, userH, resizing = nil, nil, false -- ukuran pilihan pengguna dari pegangan resize
local goalKey, animUntil = "", 0
local resizeGrip -- dibuat di bawah
local function applyWindow()
	local vw, vh = viewport()
	local w, h, pos
	if maximized then
		w, h = math.min(470, vw - 16), vh - 52
		pos = UDim2.fromOffset(math.max(0, (vw - w) / 2), 44)
	else
		w = math.min(userW or 320, vw - 16)
		if userH then
			h = math.min(userH, vh - 60)
		elseif math.abs(windowScale.Scale - 1) < 0.001 or not activePage then
			local content = activePage and activePage.layout.AbsoluteContentSize.Y or 200
			h = math.min(content + 120, vh - 70)
		else
			return -- sedang dianimasikan: AbsoluteContentSize ikut terskala, jangan dipakai
		end
	end
	h = math.max(h, 170)
	local goal = { Size = UDim2.fromOffset(w, h), Position = pos or pendingPos }
	pendingPos = nil
	local key = ("%d,%d,%s"):format(w, h, tostring(maximized))
	if resizing then
		goalKey, window.Size = key, goal.Size
	elseif key ~= goalKey then
		goalKey, animUntil = key, os.clock() + 0.32
		FX.tween(window, 0.3, goal)
	elseif os.clock() >= animUntil then
		window.Size = goal.Size
		if goal.Position then window.Position = goal.Position end
	end
end

-- posisi dan lebar memakai skala, jadi ikut menyesuaikan saat jendela diubah ukurannya
local function layoutTabs(animate)
	local total = #pages - 1 + TAB_ACTIVE_WEIGHT
	local before = 0
	for _, p in ipairs(pages) do
		local on = p == activePage
		local weight = on and TAB_ACTIVE_WEIGHT or 1
		local position, size = UDim2.new(before / total, 1, 0, 0), UDim2.new(weight / total, -2, 1, 0)
		p.name.Visible = on
		p.iconLabel.TextTransparency = on and 0 or 0.35
		if animate then
			FX.tween(p.tab, 0.28, { Position = position, Size = size })
			if on then
				p.name.TextTransparency = 1
				FX.tween(p.name, 0.3, { TextTransparency = 0 })
				FX.tween(tabIndicator, 0.28, { Position = position, Size = size })
			end
		else
			p.tab.Position, p.tab.Size = position, size
			if on then tabIndicator.Position, tabIndicator.Size = position, size end
		end
		before += weight
	end
end

local function selectPage(page)
	local previous = activePage
	activePage = page
	for _, p in ipairs(pages) do p.frame.Visible = p == page end
	layoutTabs(previous ~= nil)
	if previous and previous ~= page then
		local direction = (page.index > previous.index) and 1 or -1
		page.frame.Position = UDim2.fromOffset(46 * direction, 90)
		FX.tween(page.frame, 0.34, { Position = UDim2.fromOffset(0, 90) })
		FX.pop(logo, 0.5)
	end
	logo.Text = page.icon
	applyWindow()
end

function UI.page(icon, name)
	tabCount += 1
	local tab = make("TextButton", {
		BackgroundTransparency = 1, Text = "", ZIndex = 2, BorderSizePixel = 0,
	}, tabBar)
	corner(tab, 14)
	FX.interactive(tab, 14)
	local content = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 2 }, tab)
	make("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center,
		VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder,
	}, content)
	local iconLabel = make("TextLabel", {
		Size = UDim2.fromOffset(18, 18), BackgroundTransparency = 1, Text = icon, TextSize = 15,
		Font = Enum.Font.GothamBold, TextColor3 = Theme.text, LayoutOrder = 1, ZIndex = 2,
	}, content)
	local nameLabel = make("TextLabel", {
		Size = UDim2.fromOffset(0, 18), AutomaticSize = Enum.AutomaticSize.X, BackgroundTransparency = 1, Text = name,
		TextSize = 11, Font = Enum.Font.GothamBlack, TextColor3 = Theme.onAccent, Visible = false, LayoutOrder = 2, ZIndex = 2,
	}, content)
	local frame = make("ScrollingFrame", {
		Position = UDim2.fromOffset(0, 90), Size = UDim2.new(1, 0, 1, -110), BackgroundTransparency = 1, BorderSizePixel = 0,
		ScrollBarThickness = 4, ScrollBarImageColor3 = Theme.yellowDeep, AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(), Visible = false,
	}, window)
	padding(frame, 0, 2)
	local layout = make("UIListLayout", {
		Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder, HorizontalAlignment = Enum.HorizontalAlignment.Center,
	}, frame)
	local page = {
		frame = frame, layout = layout, tab = tab, iconLabel = iconLabel, name = nameLabel,
		icon = icon, order = 0, index = tabCount,
	}
	pages[#pages + 1] = page
	hubConnect(tab.Activated, function() selectPage(page) end)
	hubConnect(layout:GetPropertyChangedSignal("AbsoluteContentSize"), function() pcall(applyWindow) end)
	if not activePage then selectPage(page) else layoutTabs(false) end
	return page
end

-- gembok kecil di sudut tab untuk fitur yang tidak tersedia bagi role ini
function UI.lockTab(page)
	make("TextLabel", {
		AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -1, 0, 0), Size = UDim2.fromOffset(11, 11),
		BackgroundTransparency = 1, Text = "🔒", TextSize = 8, ZIndex = 3,
	}, page.tab)
end

-- kartu putih berjudul; komponen disusun di dalamnya
function UI.card(page, title)
	page.order += 1
	local frame = make("Frame", {
		Size = UDim2.new(1, -16, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = Theme.white,
		BorderSizePixel = 0, LayoutOrder = page.order,
	}, page.frame)
	corner(frame, 12)
	stroke(frame)
	padding(frame, 8, 8)
	make("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, frame)
	local card = { frame = frame, order = 0 }
	if title then
		UI.place(card, label(nil, { Size = UDim2.new(1, 0, 0, 16), Text = title, Font = Enum.Font.GothamBlack, TextColor3 = Theme.yellowDeep }))
	end
	return card
end
function UI.place(card, inst)
	card.order += 1
	inst.LayoutOrder = card.order
	inst.Parent = card.frame
	return inst
end
function UI.button(card, text, kind, onTap)
	local b = UI.place(card, button(nil, text, UDim2.new(1, 0, 0, 34), kind))
	hubConnect(b.Activated, onTap)
	return b
end

-- sakelar geser; mengembalikan fungsi refresh yang membaca keadaan asli lewat get()
function UI.toggle(card, text, get, onTap)
	local row = UI.place(card, make("TextButton", {
		Size = UDim2.new(1, 0, 0, 36), BackgroundColor3 = Theme.cream, Text = "", BorderSizePixel = 0, AutoButtonColor = false,
	}, nil))
	corner(row, 8)
	label(row, { Position = UDim2.fromOffset(10, 0), Size = UDim2.new(1, -68, 1, 0), Text = text, TextSize = 13 })
	local track = make("Frame", {
		Position = UDim2.new(1, -52, 0.5, -11), Size = UDim2.fromOffset(44, 22), BackgroundColor3 = Theme.off, BorderSizePixel = 0,
	}, row)
	corner(track, 11)
	FX.interactive(row, 8)
	local knob = make("Frame", {
		Position = UDim2.fromOffset(2, 2), Size = UDim2.fromOffset(18, 18), BackgroundColor3 = Theme.snow, BorderSizePixel = 0,
	}, track)
	corner(knob, 9)
	local shown
	local function refresh()
		local on = get() and true or false
		if on == shown then return end
		local first = shown == nil
		shown = on
		local trackColor = on and Theme.yellow or Theme.off
		local rowColor = on and Theme.yellowSoft or Theme.cream
		local goal = UDim2.fromOffset(on and 24 or 2, 2)
		if first then
			track.BackgroundColor3, row.BackgroundColor3, knob.Position = trackColor, rowColor, goal
		else
			FX.tween(track, 0.22, { BackgroundColor3 = trackColor })
			FX.tween(row, 0.22, { BackgroundColor3 = rowColor })
			FX.tween(knob, 0.28, { Position = goal }, Enum.EasingStyle.Back)
		end
	end
	refresh()
	hubConnect(row.Activated, function()
		onTap()
		refresh()
	end)
	return refresh, row
end
-- baris "label  [-] [+]"
function UI.stepper(card, text, onMinus, onPlus)
	local row = UI.place(card, make("Frame", { Size = UDim2.new(1, 0, 0, 34), BackgroundColor3 = Theme.cream, BorderSizePixel = 0 }, nil))
	corner(row, 8)
	label(row, { Position = UDim2.fromOffset(10, 0), Size = UDim2.new(1, -100, 1, 0), Text = text, TextSize = 13 })
	local minus = button(row, "−", UDim2.fromOffset(38, 28), "soft")
	minus.Position = UDim2.new(1, -84, 0, 3)
	local plus = button(row, "+", UDim2.fromOffset(38, 28), "yellow")
	plus.Position = UDim2.new(1, -41, 0, 3)
	hubConnect(minus.Activated, onMinus)
	hubConnect(plus.Activated, onPlus)
end
function UI.status(card, height)
	local box = UI.place(card, label(nil, {
		Size = UDim2.new(1, 0, 0, height), Text = "...", TextSize = 11, BackgroundTransparency = 0,
		BackgroundColor3 = Theme.yellowSoft, TextYAlignment = Enum.TextYAlignment.Top,
	}))
	corner(box, 8)
	padding(box, 8, 6)
	return box
end
-- kartu "fitur terkunci" bersama: pesan sesuai role + tombol salin username Discord (tanpa @)
function UI.lockNotice(page, title)
	local contact = "jestkidding_"
	local card = UI.card(page, title)
	UI.place(card, label(nil, {
		Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, TextWrapped = true, TextSize = 12,
		Text = "Fitur ini tidak tersedia untuk role " .. tostring(Role.tier) .. ". Upgrade role anda ke Discord owner : @" .. contact,
	}))
	local idle, copying = "Salin Username Discord", false
	local copyButton
	copyButton = UI.button(card, idle, "yellow", function()
		if copying then return end
		copying = true
		local copy = setclipboard or toclipboard
		local ok = copy ~= nil and pcall(copy, contact)
		copyButton.Text = ok and "Username tersalin ✓" or ("Gagal menyalin, ketik manual: " .. contact)
		task.delay(2, function()
			copyButton.Text = idle
			copying = false
		end)
	end)
end
function UI.setBadge(text)
	badge.Text = text or BRAND.subtitle
end
UI.connect = hubConnect

-- sub-menu di dalam satu tab: deretan tombol di atas, tiap tombol membuka satu "sub-halaman" berisi kartu.
-- Sub-halaman dipakai persis seperti page biasa oleh UI.card/UI.place (punya .frame dan .order).
function UI.subMenu(page, names)
	page.order += 1
	local bar = make("Frame", {
		Size = UDim2.new(1, -16, 0, 32), BackgroundColor3 = Theme.white, BorderSizePixel = 0, LayoutOrder = page.order,
	}, page.frame)
	corner(bar, 10)
	stroke(bar)
	padding(bar, 3, 3)
	local subs, buttons = {}, {}
	local count = #names
	local function show(index)
		for i, sub in ipairs(subs) do
			local on = i == index
			sub.frame.Visible = on
			FX.tween(buttons[i], 0.2, {
				BackgroundColor3 = on and Theme.yellow or Theme.cream,
				TextColor3 = on and Theme.onAccent or Theme.textMuted,
			})
		end
	end
	for i, name in ipairs(names) do
		local btn = make("TextButton", {
			Position = UDim2.new((i - 1) / count, 1, 0, 0), Size = UDim2.new(1 / count, -2, 1, 0),
			BackgroundColor3 = Theme.cream, Text = name, TextSize = 12, Font = Enum.Font.GothamBold,
			TextColor3 = Theme.textMuted, BorderSizePixel = 0,
		}, bar)
		corner(btn, 8)
		FX.interactive(btn, 8)
		buttons[i] = btn
		page.order += 1
		local frame = make("Frame", {
			Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1,
			BorderSizePixel = 0, LayoutOrder = page.order, Visible = false,
		}, page.frame)
		local layout = make("UIListLayout", {
			Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder, HorizontalAlignment = Enum.HorizontalAlignment.Center,
		}, frame)
		subs[i] = { frame = frame, layout = layout, order = 0, name = name }
		hubConnect(btn.Activated, function() show(i) end)
	end
	show(1)
	return subs
end

local switching = false -- mencegah ketukan ganda saat animasi berjalan
hubConnect(minBtn.Activated, function()
	if switching then return end
	switching = true
	bubble.Position = window.Position
	FX.tween(windowScale, 0.22, { Scale = 0.12 }, Enum.EasingStyle.Back, Enum.EasingDirection.In)
	task.spawn(function()
		task.wait(0.22)
		window.Visible, bubble.Visible = false, true
		windowScale.Scale = 1
		FX.pop(bubble, 0.2, 0.4)
		switching = false
	end)
end)
hubConnect(maxBtn.Activated, function()
	maximized = not maximized
	if maximized then restorePos = window.Position
	else pendingPos = restorePos end
	maxBtn.Text = maximized and "❐" or "□"
	resizeGrip.Visible = not maximized
	applyWindow()
end)
hubConnect(closeBtn.Activated, function()
	if switching then return end
	switching = true
	FX.tween(windowScale, 0.2, { Scale = 0 }, Enum.EasingStyle.Back, Enum.EasingDirection.In)
	task.spawn(function()
		task.wait(0.2)
		env.JestHubCleanup()
	end)
end)
makeDraggable(header, window)
makeDraggable(bubble, bubble, function()
	if switching then return end
	if not maximized then window.Position = bubble.Position end
	window.Visible, bubble.Visible = true, false
	FX.pop(window, 0.15, 0.36)
	applyWindow()
end)

-- pegangan resize di pojok kanan bawah: geser untuk ubah ukuran, ketuk untuk kembali otomatis
resizeGrip = make("TextButton", {
	AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -2, 1, -1), Size = UDim2.fromOffset(34, 19),
	BackgroundColor3 = Theme.cream, Text = "◢", TextSize = 12, Font = Enum.Font.GothamBold,
	TextColor3 = Theme.yellow, BorderSizePixel = 0, ZIndex = 25,
}, window)
corner(resizeGrip, 9)
FX.interactive(resizeGrip, 9)
do
	local dragInput, dragStart, startW, startH, moved
	hubConnect(resizeGrip.InputBegan, function(input)
		local t = input.UserInputType
		if not maximized and (t == Enum.UserInputType.Touch or t == Enum.UserInputType.MouseButton1) then
			dragInput, dragStart, moved = input, input.Position, false
			startW, startH = window.Size.X.Offset, window.Size.Y.Offset
		end
	end)
	hubConnect(UIS.InputChanged, function(input)
		if not dragInput then return end
		local mouse = dragInput.UserInputType == Enum.UserInputType.MouseButton1
			and input.UserInputType == Enum.UserInputType.MouseMovement
		if input ~= dragInput and not mouse then return end
		local d = input.Position - dragStart
		if math.abs(d.X) + math.abs(d.Y) > 6 then moved = true end
		if not moved then return end
		local vw, vh = viewport()
		userW = math.clamp(startW + d.X, 270, math.max(270, math.min(560, vw - 16)))
		userH = math.clamp(startH + d.Y, 170, math.max(170, vh - 60))
		resizing = true
		applyWindow()
	end)
	hubConnect(UIS.InputEnded, function(input)
		if dragInput and (input == dragInput or (dragInput.UserInputType == Enum.UserInputType.MouseButton1
			and input.UserInputType == Enum.UserInputType.MouseButton1)) then
			dragInput, resizing = nil, false
			if not moved then
				userW, userH = nil, nil
				applyWindow()
			end
		end
	end)
end

-- layar pembuka, lalu jendela muncul
do
	window.Visible = false
	local splash = make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.45), Size = UDim2.fromOffset(230, 150),
		BackgroundColor3 = Theme.bg, BorderSizePixel = 0, ZIndex = 50,
	}, gui)
	corner(splash, 18)
	FX.spinStroke(stroke(splash, Theme.yellow, 2), Color3.fromRGB(110, 74, 6), Color3.fromRGB(255, 232, 140), 1.6)
	local splashScale = FX.pop(splash, 0.4, 0.45)
	local ring = make("TextLabel", {
		AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 16), Size = UDim2.fromOffset(58, 58),
		BackgroundColor3 = Theme.headerBg, Text = "JH", TextSize = 18, Font = Enum.Font.GothamBlack,
		TextColor3 = Theme.yellow, BorderSizePixel = 0,
	}, splash)
	corner(ring, 29)
	FX.halo(ring, Theme.yellow, 29, 1.1)
	local picture = make("ImageLabel", {
		Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Image = "", ScaleType = Enum.ScaleType.Fit, ZIndex = 2,
	}, ring)
	corner(picture, 29)
	loadRemoteImage(picture, LOGO_URL)
	FX.shimmer(label(splash, {
		Position = UDim2.fromOffset(0, 82), Size = UDim2.new(1, 0, 0, 22), Text = BRAND.title, TextSize = 20,
		Font = Enum.Font.GothamBlack, TextColor3 = Theme.snow, TextXAlignment = Enum.TextXAlignment.Center,
	}), Theme.yellow, Theme.snow, 1.3)
	label(splash, {
		Position = UDim2.fromOffset(0, 105), Size = UDim2.new(1, 0, 0, 14), Text = "Role: " .. string.upper(Role.tier),
		TextSize = 11, TextColor3 = Theme.textMuted, TextXAlignment = Enum.TextXAlignment.Center,
	})
	local track = make("Frame", {
		Position = UDim2.new(0, 28, 1, -20), Size = UDim2.new(1, -56, 0, 5), BackgroundColor3 = Theme.cream, BorderSizePixel = 0,
	}, splash)
	corner(track, 3)
	local fill = make("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = Theme.yellow, BorderSizePixel = 0 }, track)
	corner(fill, 3)
	FX.tween(fill, 1.2, { Size = UDim2.fromScale(1, 1) }, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
	task.spawn(function()
		task.wait(1.35)
		FX.tween(splashScale, 0.22, { Scale = 0 }, Enum.EasingStyle.Back, Enum.EasingDirection.In)
		task.wait(0.22)
		splash:Destroy()
		if UI.alive then
			window.Visible = true
			FX.pop(window, 0.6, 0.45)
			applyWindow()
		end
	end)
end

local fishPage = UI.page("🎣", "Fishing")
local huntPage = UI.page("🏹", "Hunting")
if Role.tier ~= "Premium" and Role.tier ~= "Owner" then
	UI.lockTab(huntPage)
end
local divePage = UI.page("🤿", "Diving")
local mazePage = UI.page("🧭", "Maze")
if Role.tier ~= "Premium" and Role.tier ~= "Owner" then
	UI.lockTab(mazePage)
end
local miscPage = UI.page("🧰", "Misc")
local miscSubs = UI.subMenu(miscPage, { "Graphic", "Name Tag" })
local gfxSub, tagSub = miscSubs[1], miscSubs[2]
local profilePage = UI.page("👤", "Profil")
-- tab khusus Owner. Fitur Owner baru: tambahkan namanya di daftar subMenu, lalu pakai ownerSubs[n].
local rolePage
if Role.tier == "Owner" then
	local ownerPage = UI.page("👑", "Owner Only")
	local ownerSubs = UI.subMenu(ownerPage, { "Add Role" })
	rolePage = ownerSubs[1]
end

-- ===================================================================
-- FITUR MANCING
-- ===================================================================
local function startFishing(UI, page)
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local UIS = game:GetService("UserInputService")
local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")

local lp = Players.LocalPlayer
local env = (getgenv and getgenv()) or _G
if env.FishAutoCleanup then pcall(env.FishAutoCleanup) end

local function bootNotify(text)
	warn("[FishAuto] " .. text)
	pcall(function()
		game:GetService("StarterGui"):SetCore("SendNotification", { Title = "FishAuto", Text = text, Duration = 10 })
	end)
end

-- ===== modul game (path dari require() di dump) =====
local Store, Fish, FishRules, Charm
do
	local ok, err = pcall(function()
		local game_ = RS:WaitForChild("Game", 10)
		local shared = RS:WaitForChild("Shared", 10)
		Store = require(game_:WaitForChild("Stores", 10):WaitForChild("FishingStore", 10))
		Fish = require(shared:WaitForChild("Data", 10):WaitForChild("Fish", 10))
		FishRules = require(shared:WaitForChild("Modules", 10):WaitForChild("FishRules", 10))
	end)
	if not ok or not (Store and Fish and FishRules) then
		bootNotify("Gagal memuat modul game: " .. tostring(err))
		return
	end
	pcall(function() Charm = require(RS:WaitForChild("Packages", 5):WaitForChild("Charm", 5)) end)
end
-- modul yang dipakai AutoPilot untuk syarat melempar (opsional)
local HotbarStore, HotbarRules, HUDStore, Fun, AutoFishRules, FightPlay, FightRules, FightBot
pcall(function() FightPlay = require(RS.Shared.Modules.FightPlay) end)
pcall(function() FightRules = require(RS.Shared.Modules.FightRules) end)
pcall(function() FightBot = require(RS.Shared.Modules.FightBot) end)
pcall(function() AutoFishRules = require(RS.Shared.Modules.AutoFishRules) end)
pcall(function() HotbarStore = require(RS.Game.Stores.HotbarStore) end)
pcall(function() HUDStore = require(RS.Game.Stores.HUDStore) end)
pcall(function() HotbarRules = require(RS.Shared.Modules.HotbarRules) end)
pcall(function() Fun = require(RS.Shared.Modules.Admin.Fun) end)

local OPT = {
	TickSecs = 0.5,
	ThresholdDefault = 20,
	BagMaxFallback = 100,     -- dipakai hanya bila FishingStore.capacity() belum terbaca
	SellCooldown = 15,        -- detik antar percobaan jual
	SellFailCooldown = 60,    -- detik setelah jual gagal
	FavSettle = 1.2,          -- tunggu setelah favorit sebelum menjual (batch kirim 0.35 detik)
	TeleportSettle = 0.6,     -- tunggu setelah teleport sebelum mengirim jual
	SaleTimeout = 6,
	IdleTimeout = 25,         -- tunggu pancing idle sebelum teleport jual
	HoldAfterStop = 8,        -- jangan paksa auto lagi sekian detik setelah server menghentikan (full/land/fly)
	AutoIdleWarn = 25,        -- peringatan jika auto ON tapi tidak ada aktivitas
	EquipEvery = 3,           -- detik antar percobaan equip pancing
	StuckStage = 75,          -- detik stage non-idle tanpa kegiatan sebelum direset (anti-macet)
	SellerTag = "FishSeller", -- dari Seller.luau
	AtSellerWait = 2.5,       -- tunggu Store.atSeller menjadi true setelah teleport
	WorkerTimeout = 6,        -- detik tanpa detak sebelum worker dimulai ulang
	ReactMin = 0.10, ReactMax = 0.18, -- reaksi menjawab panah (detik); dibatasi agar tetap Perfect
	TapRateMin = 8.5, TapRateMax = 10.5, TapRateBehind = 11, -- tap/detik (server menolak > FightRules.TAP_MAX = 12)
	TapStartMin = 0.25, TapStartMax = 0.4,
	StrikeMargin = 0.06,      -- jarak aman dari tepi zona Perfect (detik pada sweep)
	FarCooldown = 600,        -- detik berhenti mencoba jual di tempat setelah server menolak 'far'
	FarMoveRetry = 25,        -- coba lagi bila pemain sudah berpindah sejauh ini sejak ditolak 'far'
	LockPosTol = 0.35,        -- geser horizontal (stud) sebelum dikembalikan
	LockYawTol = math.rad(2), -- selisih arah badan sebelum dikembalikan
	LockResetDist = 15,       -- perpindahan sejauh ini dianggap teleport/dipindah game: simpan titik baru
	LockResume = 0.35,        -- detik setelah joystick dilepas sebelum titik baru disimpan
	ReturnGuard = 3,          -- detik setelah teleport jual: titik pancing dipaksa, tidak diganti
	SellDepths = { 2.5, 1.5 },  -- stud di bawah kaki penjual (titik tengah badan); dicoba berurutan bila 'far'
	SellSurfaceFallback = false, -- true: bila bawah tanah ditolak 'far', coba di permukaan (terlihat orang lain)
	UnderWait = 1.5,          -- tunggu Store.atSeller di bawah tanah; jual tetap dikirim walau tidak menjadi true
	UnsitTimeout = 2,         -- tunggu lepas dari kursi
	ResitTimeout = 6,         -- batas mencoba duduk kembali (kursi punya jeda sebelum bisa diduduki lagi)
	CastPower = 1,            -- target power lemparan saat auto (CastRules: zona Perfect mulai 0.9)
}

local S = {
	alive = true,
	favOn = false, selected = {}, favCount = 0,
	fishOn = false, equipOn = true, lastEquip = -1e9, holdUntil = 0, holdReason = nil, lastActivity = os.clock(), lastBagN = 0,
	sellOn = false, wanted = OPT.ThresholdDefault, threshold = OPT.ThresholdDefault,
	perfectOn = true, fightActive = false, autoWasOn = false, fightStart = 0, lastFight = nil,
	allowTeleport = true, sellBusy = false, farUntil = 0, inPlaceOk = false,
	sellerSeen = nil, stuckOn = true, nudges = 0, idleSince = os.clock(),
	tripBusy = false, lastTrip = -1e9, cooldownUntil = 0, lastSale = nil,
	msg = "siap", rarities = {}, errCount = 0,
}
local connections = {}
local function connect(sig, fn)
	local c = sig:Connect(fn)
	connections[#connections + 1] = c
	return c
end
local lastErr
local function safe(name, fn, ...)
	local ok, e = pcall(fn, ...)
	if not ok then
		lastErr = name .. ": " .. tostring(e)
		S.errCount += 1
		if S.errCount <= 20 then warn("[FishAuto] " .. lastErr) end
	end
	return ok, e
end
local function getRoot()
	local ch = lp.Character
	return ch and ch:FindFirstChild("HumanoidRootPart")
end
local function alive()
	local ch = lp.Character
	local h = ch and ch:FindFirstChildOfClass("Humanoid")
	return h ~= nil and h.Health > 0
end
local function peek(atom)
	if Charm and Charm.peek then
		local ok, v = pcall(Charm.peek, atom)
		if ok then return v end
	end
	return atom()
end
local function waitUntil(fn, timeout)
	local t0 = os.clock()
	while S.alive and os.clock() - t0 < timeout do
		if fn() then return true end
		task.wait(0.1)
	end
	return fn() and true or false
end

-- ===== bag =====
local function bagList()
	local b = peek(Store.bag)
	return type(b) == "table" and b or {}
end
local function rarityOf(fish)
	local ok, sp = pcall(Fish.get, fish.species)
	return ok and sp and sp.rarity or nil
end
local function sellableList()
	local out = {}
	for _, e in ipairs(bagList()) do
		if e.fish and not e.fish.favorite then out[#out + 1] = e end
	end
	return out
end
local function capacity()
	local ok, c = pcall(Store.capacity)
	return ok and type(c) == "number" and c or 0
end

local function maxBag()
	local cap = capacity()
	return cap > 0 and math.floor(cap) or OPT.BagMaxFallback
end
local function parseThreshold(text, max)
	local digits = string.match(tostring(text), "^%s*(%d+)%s*$")
	local n = digits and tonumber(digits)
	if not n or n < 1 then return nil end
	return math.min(n, max)
end
-- Batas dihitung dari seluruh ikan di tas, termasuk ikan favorit.
-- Ikan favorit tidak dijual; cukup pastikan ada ikan non-favorit untuk dijual.
local function shouldSell(total, sellable, threshold)
	return total >= threshold and sellable > 0
end

-- ===== rarity (dari Data.Fish saat berjalan) =====
do
	local list = {}
	local ok = pcall(function()
		for idx, name in Fish.rarities() do
			if type(name) == "string" then list[#list + 1] = { idx = idx, name = name } end
		end
	end)
	if not ok or #list == 0 then
		-- cadangan: kumpulkan dari spesies
		local seen = {}
		pcall(function()
			for _, sp in Fish.list() do
				if type(sp.rarity) == "string" and not seen[sp.rarity] then
					seen[sp.rarity] = true
					list[#list + 1] = { idx = #list + 1, name = sp.rarity }
				end
			end
		end)
	end
	table.sort(list, function(a, b) return a.idx > b.idx end) -- indeks lebih tinggi = lebih langka (lihat FishRules.ordered)
	S.rarities = list
	for _, r in ipairs(list) do
		local okR, info = pcall(Fish.rarity, r.name)
		if okR and type(info) == "table" and info.lucky then S.selected[r.name] = true end
	end
end

-- ===== auto favorit =====
local function favoritePass()
	local n = 0
	for _, e in ipairs(bagList()) do
		local f = e.fish
		if f and not f.favorite then
			local r = rarityOf(f)
			if r and S.selected[r] then
				if safe("favorite", Store.favorite, e.index, true) then n += 1 end
				if n >= (FishRules.MARKS_MAX or 100) then break end
			end
		end
	end
	S.favCount += n
	return n
end

-- ===== pencarian modul klien =====
local function findModule(name)
	local roots = { RS, lp:FindFirstChild("PlayerScripts") }
	for _, root in ipairs(roots) do
		if root then
			for _, d in ipairs(root:GetDescendants()) do
				if d.Name == name and d:IsA("ModuleScript") then return d end
			end
		end
	end
	if getloadedmodules then
		local ok, mods = pcall(getloadedmodules)
		if ok and type(mods) == "table" then
			for _, m in ipairs(mods) do
				if m.Name == name then return m end
			end
		end
	end
	return nil
end
local function requireNamed(name)
	local inst = findModule(name)
	if not inst then return nil end
	local ok, mod = pcall(require, inst)
	return ok and mod or nil
end
local function deepCopy(v)
	if type(v) ~= "table" then return v end
	local out = {}
	for k, x in pairs(v) do out[k] = deepCopy(x) end
	return out
end
-- ===== handler autoState milik game (dipakai lokal) =====
local Service, origAutoState
do
	Service = requireNamed("FishingServiceClient")
	if type(Service) == "table" and type(Service.autoState) == "function" then
		origAutoState = Service.autoState
		Service.autoState = function(self, enabled, reason)
			if S.fishOn and enabled ~= true and type(reason) == "string" then
				if reason == "day" or reason == "locked" then
					return -- penolakan jam/pass dari server diabaikan
				end
				S.holdUntil = os.clock() + OPT.HoldAfterStop
				S.holdReason = reason
			end
			return origAutoState(self, enabled, reason)
		end
	end
end
-- Menyalakan/mematikan auto lewat handler game (atom auto + Angler.still + pose), tanpa menghubungi server.
local function autoOn(on)
	if Service and origAutoState then
		if safe("autoState", origAutoState, Service, on, nil) then return end
	end
	safe("auto", Store.auto, on)
end

-- ===== syarat AutoPilot (disalin dari AutoPilot.ready di dump) =====
local function heldKey()
	if not (HotbarStore and HotbarRules) then return nil end
	local tool = peek(HotbarStore.held)
	if not tool then return nil end
	local ok, key = pcall(tool.GetAttribute, tool, HotbarRules.KEY_ATTRIBUTE)
	return ok and key or nil
end
local function holdingRod() return FishRules.isRod(heldKey()) end
local function findRod()
	if not HotbarRules then return nil end
	for _, container in ipairs({ lp.Character or false, lp:FindFirstChild("Backpack") or false }) do
		if container then
			for _, t in ipairs(container:GetChildren()) do
				if t:IsA("Tool") then
					local ok, key = pcall(t.GetAttribute, t, HotbarRules.KEY_ATTRIBUTE)
					if ok and FishRules.isRod(key) then return t end
				end
			end
		end
	end
	return nil
end
local function equipRod()
	local ch = lp.Character
	local hum = ch and ch:FindFirstChildOfClass("Humanoid")
	local rod = findRod()
	if hum and rod then
		safe("equip", hum.EquipTool, hum, rod)
		return true
	end
	return false
end
local function castBlocker()
	if HotbarStore and HotbarRules and not holdingRod() then return "pegang pancing (rod)" end
	if HUDStore and peek(HUDStore.forceHidden) == true then return "HUD tersembunyi (cutscene?)" end
	if Fun and Fun.isFlying then
		local ok, flying = pcall(Fun.isFlying, lp)
		if ok and flying then return "sedang terbang" end
	end
	return nil
end

-- ===== lemparan Perfect (aktif otomatis bersama auto pancing) =====
-- CastRules.heldFor(power) = lama tombol ditahan untuk mencapai power itu. Selama auto, permintaan power berapa pun
-- dijawab dengan lama tahan untuk CastPower. BELUM TERBUKTI bahwa AutoPilot memakai fungsi ini (sumbernya belum ada),
-- karena itu pemakaiannya dihitung dan ditampilkan di status. reach() hanya diamati, tidak diubah.
local Cast = { method = nil, why = nil, calls = 0, asked = nil, reachPower = nil, restores = {} }
-- gerbang role: untuk Basic, CastRules.heldFor TIDAK dipasangi pembungkus sama
-- sekali, jadi lemparan jatuh ke power bawaan game (acak sesuai timing pemain/
-- auto), bukan dipaksa Perfect. Premium/Owner tetap dapat lemparan Perfect.
if Role.limited then
	warn("[FishAuto] role " .. Role.tier .. ": lemparan Perfect tidak dipasang (acak seperti bawaan game)")
elseif true then
	local ok, err = pcall(function()
		local CastRules = require(RS.Shared.Modules.CastRules)
		assert(type(CastRules.heldFor) == "function", "CastRules.heldFor tidak ada")
		local peakHeld = CastRules.heldFor(OPT.CastPower)
		assert(type(peakHeld) == "number" and peakHeld == peakHeld and peakHeld > 0, "heldFor memberi nilai tidak wajar")
		assert(CastRules.zone(CastRules.power(peakHeld)).name == "Perfect", "CastPower tidak jatuh di zona Perfect")

		-- pasang pembungkus: tabel biasa, tabel beku (setreadonly), atau hookfunction
		local function install(name, build)
			local original = CastRules[name]
			local frozen = table.isfrozen ~= nil and table.isfrozen(CastRules)
			if not frozen or setreadonly then
				local wrapper = build(original)
				if frozen then setreadonly(CastRules, false) end
				CastRules[name] = wrapper
				if frozen then setreadonly(CastRules, true) end
				assert(CastRules[name] == wrapper, "gagal mengganti " .. name)
				Cast.restores[#Cast.restores + 1] = function()
					if CastRules[name] ~= wrapper then return end
					if frozen then setreadonly(CastRules, false) end
					CastRules[name] = original
					if frozen then setreadonly(CastRules, true) end
				end
				return "tabel"
			end
			assert(hookfunction, "executor tidak punya setreadonly maupun hookfunction")
			local call = original
			-- setelah hub ditutup pembungkus hanya meneruskan, jadi hook aman dibiarkan terpasang
			local old = hookfunction(original, build(function(...) return call(...) end))
			assert(type(old) == "function", "hookfunction tidak mengembalikan fungsi asli")
			call = old
			return "hook"
		end

		Cast.method = install("heldFor", function(original)
			return function(power, ...)
				if S.alive and S.fishOn then
					Cast.calls += 1
					Cast.asked = power
					if Cast.calls == 1 then
						local okInfo, source = pcall(debug.info, 2, "s")
						warn("[FishAuto] heldFor dipanggil oleh " .. tostring(okInfo and source or "?"))
					end
					return peakHeld
				end
				return original(power, ...)
			end
		end)
		pcall(install, "reach", function(original)
			return function(power, ...)
				if S.alive and S.fishOn then Cast.reachPower = power end
				return original(power, ...)
			end
		end)
	end)
	if not ok then
		Cast.method, Cast.why = nil, tostring(err)
		warn("[FishAuto] lemparan Perfect tidak terpasang: " .. Cast.why)
	end
end
-- ===== kunci arah ke air =====
local Lock = { anchor = nil, movedAt = -1e9, hum = nil, autoRotate = nil, controls = nil, fixes = 0 }
local function flatLook(cf)
	local v = cf.LookVector
	local f = Vector3.new(v.X, 0, v.Z)
	return f.Magnitude > 0.01 and f.Unit or nil
end
local function lockError(cur, anchor)
	local d = cur.Position - anchor.pos
	local dist = math.sqrt(d.X * d.X + d.Z * d.Z)
	local look = flatLook(cur)
	if not look then return dist, math.pi end
	return dist, math.acos(math.clamp(look:Dot(anchor.look), -1, 1))
end
local function restoreAutoRotate()
	if Lock.hum then pcall(function() Lock.hum.AutoRotate = Lock.autoRotate end) end
	Lock.hum, Lock.autoRotate = nil, nil
end
local function releaseLock()
	restoreAutoRotate()
	Lock.anchor = nil
end
local function captureAnchor()
	local root = getRoot()
	local look = root and flatLook(root.CFrame)
	Lock.anchor = look and { pos = root.Position, look = look, char = lp.Character } or nil
end
local function getControls()
	if not Lock.controls then
		pcall(function()
			Lock.controls = require(lp.PlayerScripts:FindFirstChild("PlayerModule")):GetControls()
		end)
	end
	return Lock.controls
end
local function userMoving(hum)
	local c = getControls()
	if c then
		local ok, m = pcall(function() return c:GetMoveVector().Magnitude end)
		if ok and m > 0.1 then return true end
	end
	-- cadangan: MoveDirection hanya dipercaya saat idle (saat minigame bisa berasal dari game)
	return peek(Store.stage) == "idle" and peek(Store.play) == nil and hum.MoveDirection.Magnitude > 0.1
end
local function lockFrame()
	if not S.fishOn then return end
	-- Lock tetap menyimpan anchor, tetapi tidak mengoreksi posisi selama seluruh transaksi Auto Sell.
	-- Ini mencegah Heartbeat lock menarik karakter kembali saat teleport ke penjual atau pulang.
	if S.tripBusy or S.tripMoving then restoreAutoRotate() return end
	local ch = lp.Character
	local hum = ch and ch:FindFirstChildOfClass("Humanoid")
	local root = getRoot()
	if not (hum and root and alive()) then releaseLock() return end
	local flying = false
	if Fun and Fun.isFlying then
		local ok, v = pcall(Fun.isFlying, lp)
		flying = ok and v == true
	end
	local now = os.clock()
	if hum.SeatPart or flying or userMoving(hum) then
		Lock.movedAt = now
		releaseLock()
		return
	end
	if now - Lock.movedAt < OPT.LockResume then return end
	if not Lock.anchor or Lock.anchor.char ~= ch then captureAnchor() end
	local a = Lock.anchor
	if not a then return end
	local dist, angle = lockError(root.CFrame, a)
	if dist > OPT.LockResetDist and now >= (S.returnUntil or 0) then captureAnchor() return end
	if Lock.hum ~= hum then
		restoreAutoRotate()
		Lock.hum, Lock.autoRotate = hum, hum.AutoRotate
	end
	hum.AutoRotate = false
	if dist > OPT.LockPosTol or angle > OPT.LockYawTol then
		local pos = Vector3.new(a.pos.X, root.Position.Y, a.pos.Z) -- tinggi mengikuti fisika
		root.CFrame = CFrame.lookAt(pos, pos + a.look)
		local vel = root.AssemblyLinearVelocity
		root.AssemblyLinearVelocity = Vector3.new(0, vel.Y, 0)
		root.AssemblyAngularVelocity = Vector3.new(0, 0, 0)
		Lock.fixes += 1
	end
end
connect(RunService.Heartbeat, function()
	if S.alive then safe("lock", lockFrame) end
end)

-- ===== auto pancing =====
local function nudgeAfter()
	local first = AutoFishRules and AutoFishRules.FIRST or 0.6
	local recast = AutoFishRules and AutoFishRules.RECAST or 2.5
	return math.max(8, first + recast + 4)
end
local function resetFishing(why)
	-- meniru FishingServiceClient.rest(): atom play -> nil, stage -> idle
	safe("play", Store.play, nil)
	safe("stage", Store.stage, "idle")
	S.msg = "Pancing di-reset (" .. why .. ")"
end

local function fishTick()
	local now = os.clock()
	local n = #bagList()
	local stage = peek(Store.stage)
	local playing = peek(Store.play) ~= nil
	if stage ~= "idle" or playing or n ~= S.lastBagN then S.lastActivity = now end
	if not (stage == "idle" and not playing) then S.idleSince = now end
	S.lastBagN = n
	if not S.fishOn or S.tripBusy then
		S.idleSince = now
		return
	end
	if S.fightActive then return end -- auto sengaja dimatikan selama minigame (pemain Perfect memegang kendali)
	if now < S.holdUntil or not alive() then return end
	local cap = capacity()
	if cap > 0 and n >= cap then
		S.holdReason = "full"
		return
	end
	-- nyalakan auto bila mati (cegah penolakan server / mati di tengah jalan)
	if not peek(Store.auto) then
		autoOn(true)
		S.lastActivity, S.idleSince = now, now
	end
	-- pegang pancing
	if S.equipOn and stage == "idle" and HotbarStore and not holdingRod() and now - S.lastEquip >= OPT.EquipEvery then
		S.lastEquip = now
		equipRod()
	end
	-- AutoPilot hanya bereaksi pada perubahan atom; bila idle terlalu lama padahal syarat terpenuhi, picu ulang
	if stage == "idle" and not playing and castBlocker() == nil and now - S.idleSince > nudgeAfter() then
		S.nudges += 1
		S.idleSince = now
		autoOn(false)
		task.wait(0.25)
		if S.alive and S.fishOn then autoOn(true) end
		return
	end
	-- anti-macet: stage bukan idle terlalu lama tanpa minigame/aktivitas
	if S.stuckOn and stage ~= "idle" and not playing and now - S.lastActivity > OPT.StuckStage then
		S.lastActivity = now
		resetFishing("macet di stage " .. tostring(stage))
		autoOn(false)
		task.wait(0.25)
		if S.alive and S.fishOn then autoOn(true) end
	end
end
local function setFish(on)
	S.fishOn = on
	S.lastActivity, S.idleSince = os.clock(), os.clock()
	S.holdUntil, S.holdReason = 0, nil
	releaseLock()
	if on then
		Lock.movedAt = -1e9
		captureAnchor() -- arah saat tombol ditekan = arah ke air
		-- mulai bersih: matikan dulu lalu nyalakan, agar efek AutoPilot dihitung ulang
		autoOn(false)
		if not S.fishOn then return end -- dimatikan lagi selagi handler game masih menunggu
		autoOn(true)
		if S.equipOn and HotbarStore and not holdingRod() then S.lastEquip = os.clock(); equipRod() end
	else
		autoOn(false)
	end
end

-- ===== minigame Perfect =====
-- FightDriver menjalankan bot bawaan (FightBot) hanya bila Store.auto() == true; bot itu sengaja tidak selalu
-- Perfect. Selama minigame kita matikan atom auto (bot diam, input manual Store.strike/steer/tap aktif) dan
-- memainkan fight lewat input manual yang sama. Setelah selesai auto dinyalakan kembali.
local P = {}
local function rnd(a, b) return a + (b - a) * math.random() end
local function endFight(reason)
	if not S.fightActive then return end
	S.fightActive = false
	local st = peek(Store.play)
	if type(st) == "table" and type(st.summary) == "table" then
		S.lastFight = { phase = st.phase, summary = deepCopy(st.summary), reason = reason }
		local sm = st.summary
		S.msg = ("Minigame %s: strike %s, Perfect %d, Good %d, miss %d"):format(
			st.phase == "won" and "menang" or tostring(st.phase), tostring(sm.strike), sm.perfects or 0, sm.goods or 0, sm.misses or 0)
	end
	P = {}
	if S.autoWasOn and S.fishOn and not S.tripBusy then safe("auto", Store.auto, true) end
	S.autoWasOn = false
end
local function newPlan(st)
	local plan = { st = st }
	local zones = FightRules.zones(st.fight.strike)
	local from = zones[#zones - 1].to                -- awal zona Perfect pada sweep (0..1)
	local lo = math.min(from + OPT.StrikeMargin, 0.97)
	plan.strikeEl = rnd(lo, 0.99)                    -- sweep(el) = el untuk el <= 1 (naik)
	local window = st.fight.window or 0.55
	local hi = math.min(OPT.ReactMax, window * FightRules.PERFECT_PART - 0.06)
	plan.rMax = math.max(hi, 0.04)
	plan.rMin = math.min(OPT.ReactMin, plan.rMax - 0.01)
	return plan
end
local function perfectFrame()
	if not S.fightActive then return end
	local st = peek(Store.play)
	if type(st) ~= "table" or st.phase == nil then return endFight("selesai") end
	if st.phase == "won" or st.phase == "lost" then return endFight(st.phase) end
	if os.clock() - S.fightStart > (st.fight.limit or 90) + 8 then return endFight("batas waktu") end
	if P.st ~= st then P = newPlan(st) end
	local now = FightPlay.clock(st.startedAt, os.clock())
	local phase = st.phase
	if phase == "strike" then
		if now - st.startedAt >= P.strikeEl then Store.strike() end
	elseif phase == "arrows" then
		local a = st.arrow
		if a and not a.answered then
			if P.arrow ~= a then P.arrow = a; P.delay = rnd(P.rMin, P.rMax) end
			if now >= a.at + P.delay then Store.steer(a.dir) end   -- a.at ikut bergeser bila ada hitch
		end
	elseif phase == "tarik" then
		if P.tarikAt ~= st.tarikAt then
			P.tarikAt = st.tarikAt
			P.nextTap = st.tarikAt + rnd(OPT.TapStartMin, OPT.TapStartMax)
		end
		if now >= P.nextTap then
			Store.tap()
			local behind = FightBot and FightBot.behind and FightBot.behind(st, now)
			local rate = behind and OPT.TapRateBehind or rnd(OPT.TapRateMin, OPT.TapRateMax)
			P.nextTap = now + 1 / rate
		end
	end
end
do
	local ok = pcall(function()
		RunService:BindToRenderStep("FishAutoPerfect", Enum.RenderPriority.Input.Value + 2, function()
			if S.alive then safe("perfect", perfectFrame) end
		end)
	end)
	if not ok then lastErr = "perfect: gagal memasang RenderStep" end
end

local FightDriver, origFightStart
do
	FightDriver = requireNamed("FightDriver")
	if type(FightDriver) == "table" and type(FightDriver.start) == "function" then
		origFightStart = FightDriver.start
		FightDriver.start = function(...)
			if S.perfectOn and FightPlay and FightRules and peek(Store.auto) == true then
				S.autoWasOn = true
				S.fightActive = true
				S.fightStart = os.clock()
				P = {}
				safe("auto", Store.auto, false) -- bot bawaan diam; input manual aktif
			end
			return origFightStart(...)
		end
	end
end

-- ===== auto jual =====
local function instPos(inst)
	local ok, pos = pcall(function()
		if inst:IsA("BasePart") then return inst.Position end
		return inst:GetPivot().Position
	end)
	return ok and pos or nil
end
local function atSeller()
	local ok, v = pcall(peek, Store.atSeller)
	return ok and v == true
end
local function standPoint(target, home)
	local flat = Vector3.new(home.X - target.X, 0, home.Z - target.Z)
	local dir = flat.Magnitude > 0.1 and flat.Unit or Vector3.new(0, 0, 1)
	return target + dir * 2 + Vector3.new(0, 3, 0)
end

local function readSale(beforeId)
	local result
	waitUntil(function()
		local sv = peek(Store.sale)
		if type(sv) == "table" and sv.id ~= beforeId then result = sv return true end
		return false
	end, OPT.SaleTimeout)
	return result
end
local function currentSaleId()
	local before = peek(Store.sale)
	return type(before) == "table" and before.id or 0
end

-- ===== jual dari bawah tanah dan kursi =====
local function sellerInstance(rootPos)
	local best, bestD
	local ok, list = pcall(CollectionService.GetTagged, CollectionService, OPT.SellerTag)
	if ok and type(list) == "table" then
		for _, inst in ipairs(list) do
			local p = instPos(inst)
			if p then
				local d = (p - rootPos).Magnitude
				if not bestD or d < bestD then best, bestD = inst, d end
			end
		end
	end
	return best
end
-- titik tepat di telapak kaki penjual
local function sellerFeet(inst)
	local ok, feet = pcall(function()
		local pos, bottom, height
		if inst:IsA("BasePart") then
			pos, height = inst.Position, inst.Size.Y
			bottom = pos.Y - height / 2
		else
			local cf, size = inst:GetBoundingBox()
			pos, height = inst:GetPivot().Position, size.Y
			bottom = cf.Position.Y - height / 2
		end
		if height > 20 then bottom = pos.Y - 3 end -- bukan seukuran NPC (zona/model besar)
		return Vector3.new(pos.X, bottom, pos.Z)
	end)
	return ok and feet or nil
end
local function sellSpots(rootPos)
	local spots = {}
	local inst = sellerInstance(rootPos)
	local feet = inst and sellerFeet(inst)
	if not feet and S.sellerSeen then feet = S.sellerSeen.Position - Vector3.new(0, 3, 0) end
	if not feet then return spots end
	for _, depth in ipairs(OPT.SellDepths) do
		spots[#spots + 1] = { cf = CFrame.new(feet - Vector3.new(0, depth, 0)), under = true, depth = depth }
	end
	if OPT.SellSurfaceFallback then
		spots[#spots + 1] = { cf = CFrame.new(standPoint(feet + Vector3.new(0, 3, 0), rootPos)), under = false }
	end
	return spots
end

-- menahan badan di satu titik: tanpa tabrakan agar tidak didorong keluar tanah. Tidak memakai Anchored
-- supaya posisi tetap dikirim ke server.
local Hold = { conns = {}, parts = {}, target = nil, char = nil }
local function holdStep()
	local ch = lp.Character
	if not Hold.target or ch ~= Hold.char or not alive() then return end
	for _, d in ipairs(ch:GetDescendants()) do
		if d:IsA("BasePart") and d.CanCollide then
			Hold.parts[d] = true
			d.CanCollide = false
		end
	end
	local root = getRoot()
	if root then
		root.CFrame = Hold.target
		root.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
		root.AssemblyAngularVelocity = Vector3.new(0, 0, 0)
	end
end
local function holdStop()
	for _, c in ipairs(Hold.conns) do pcall(function() c:Disconnect() end) end
	table.clear(Hold.conns)
	Hold.target, Hold.char = nil, nil
end
local function restoreCollision()
	for part in pairs(Hold.parts) do pcall(function() part.CanCollide = true end) end
	table.clear(Hold.parts)
end
local function holdAt(char, cf)
	Hold.char, Hold.target = char, cf
	if #Hold.conns == 0 then
		for _, signal in ipairs({ RunService.Stepped, RunService.Heartbeat }) do
			Hold.conns[#Hold.conns + 1] = signal:Connect(function() safe("tahan", holdStep) end)
		end
	end
	safe("tahan", holdStep)
end

local function leaveSeat(hum)
	local seat = hum.SeatPart
	if not seat then return true end
	pcall(function() hum:SetStateEnabled(Enum.HumanoidStateType.Jumping, true) end)
	hum.Sit = false
	pcall(function() hum:ChangeState(Enum.HumanoidStateType.Jumping) end)
	if not waitUntil(function() return hum.SeatPart == nil end, OPT.UnsitTimeout) then
		pcall(function() seat:FindFirstChild("SeatWeld"):Destroy() end)
		hum.Sit = false
		if not waitUntil(function() return hum.SeatPart == nil end, 0.5) then return false end
	end
	task.wait(0.2)
	return true
end
local function sitAgain(seat, hum, home)
	local started = os.clock()
	while S.alive and alive() and os.clock() - started < OPT.ResitTimeout do
		if hum.SeatPart == seat then return true end
		if not seat.Parent or (seat.Occupant and seat.Occupant ~= hum) then return false end
		local root = getRoot()
		if root and not hum.SeatPart then
			root.CFrame = home + Vector3.new(0, 1, 0) -- jatuh ke dudukan agar sentuhan memicu duduk
			pcall(function() seat:Sit(hum) end)
		end
		task.wait(0.6)
	end
	return hum.SeatPart == seat
end

-- Teleport singkat (HANYA bila diizinkan): pindah ke penjual, jual, kembali ke titik pancing.
local function sellTeleport()
	if not S.alive or S.tripBusy or not getRoot() or not alive() then return false end
	-- Cek sebelum memulai perjalanan agar tidak teleport jika semua ikan favorit.
	if #sellableList() == 0 then
		S.msg = "Tidak ada ikan yang bisa dijual (semua favorit)"
		S.cooldownUntil = os.clock() + OPT.SellCooldown
		return false
	end
	S.tripBusy = true
	local wasAuto = peek(Store.auto)
	local tripChar, home, seat = lp.Character, nil, nil
	local cooldown = OPT.SellFailCooldown
	local ok, err = pcall(function()
		autoOn(false)
		if not waitUntil(function() return peek(Store.stage) == "idle" and peek(Store.play) == nil end, OPT.IdleTimeout) then
			S.msg = "Teleport jual dibatalkan: pancing sedang berjalan"
			return
		end
		-- Periksa ulang setelah menunggu; status favorit bisa berubah selama menunggu.
		if #sellableList() == 0 then
			S.msg = "Teleport dibatalkan: semua ikan favorit"
			return
		end
		local root = getRoot()
		local hum = tripChar and tripChar:FindFirstChildOfClass("Humanoid")
		if not (S.alive and root and hum and alive() and lp.Character == tripChar) then return end
		local spots = sellSpots(root.Position)
		if #spots == 0 then S.msg = "Lokasi penjual belum diketahui" return end
		-- pulang ke titik yang dikunci (posisi + arah ke air); bila duduk, ke posisi duduk
		local back
		local a = Lock.anchor
		seat = hum.SeatPart
		if not seat and a and a.char == tripChar then
			back = CFrame.lookAt(a.pos, a.pos + a.look)
		else
			back = root.CFrame
		end
		if seat and not leaveSeat(hum) then
			seat = nil
			S.msg = "Teleport jual dibatalkan: tidak bisa berdiri dari kursi"
			return
		end
		home = back
		S.tripMoving = true
		S.goHome = function()
			S.goHome = nil
			holdStop()
			local r = getRoot()
			if r and alive() and lp.Character == tripChar then
				S.returnUntil = os.clock() + OPT.ReturnGuard
				safe("pulang", function()
					r.CFrame = home
					r.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
				end)
			end
			restoreCollision()
		end
		local result
		for i, spot in ipairs(spots) do
			if spot.under then
				holdAt(tripChar, spot.cf)
			else
				holdStop()
				restoreCollision()
				root.CFrame = spot.cf
			end
			task.wait(OPT.TeleportSettle)
			waitUntil(atSeller, spot.under and OPT.UnderWait or OPT.AtSellerWait)
			if not (S.alive and alive() and lp.Character == tripChar) then return end
			if i == 1 and favoritePass() > 0 then task.wait(OPT.FavSettle) end -- ikan terakhir ikut dilindungi
			if not S.alive then return end
			if #sellableList() == 0 then S.msg = "Tidak ada ikan yang bisa dijual (semua favorit)" return end
			local beforeId = currentSaleId()
			local sentOk = safe("sell", Store.sell, { kind = "all" }, nil)
			result = sentOk and readSale(beforeId) or nil
			task.wait(0.2)
			if not S.alive then return end
			if not (result and result.why == "far") then
				if result and result.ok then
					cooldown = OPT.SellCooldown
					S.lastSale = result
					S.msg = ("Terjual %s ikan (%s) %s"):format(tostring(result.count), tostring(result.total),
						spot.under and ("dari bawah tanah, " .. spot.depth .. " stud") or "di permukaan")
					return
				end
				break
			end
		end
		S.msg = "Jual (teleport) gagal: " .. tostring(result and result.why or "tanpa balasan")
	end)
	if not ok then lastErr = "sellTeleport: " .. tostring(err); S.errCount += 1 end
	-- selalu pulang, juga bila terjadi error di tengah jalan (kecuali karakter mati / diganti)
	if S.goHome then
		S.goHome()
		task.wait(OPT.TeleportSettle)
		local hum = tripChar and tripChar:FindFirstChildOfClass("Humanoid")
		if seat and hum and lp.Character == tripChar then
			local okSit, sat = safe("duduk", sitAgain, seat, hum, home)
			if not (okSit and sat) and S.alive then S.msg = S.msg .. " | duduk kembali gagal, duduk manual" end
		end
	end
	holdStop()
	restoreCollision()
	S.tripMoving = false
	S.lastTrip = os.clock()
	S.cooldownUntil = os.clock() + cooldown
	S.holdUntil = 0
	if S.alive and (S.fishOn or wasAuto) then autoOn(true) end
	S.tripBusy = false
	return true
end

-- Jual dari tempat berdiri (tanpa teleport, auto pancing tidak dihentikan).
local function sellInPlace()
	if S.sellBusy or S.tripBusy then return end
	S.sellBusy = true
	local ok, err = pcall(function()
		local added = favoritePass()
		task.wait(added > 0 and OPT.FavSettle or 0.3)
		if not S.alive then return end
		if #sellableList() == 0 then
			S.msg = "Tidak ada ikan yang bisa dijual (semua favorit)"
			S.cooldownUntil = os.clock() + OPT.SellCooldown
			return
		end
		local beforeId = currentSaleId()
		local sentOk, sentErr = safe("sell", Store.sell, { kind = "all" }, nil)
		local result = sentOk and readSale(beforeId) or nil
		S.lastTrip = os.clock()
		if not sentOk then
			S.msg = "Gagal kirim jual: " .. tostring(sentErr)
			S.cooldownUntil = os.clock() + OPT.SellFailCooldown
		elseif not result then
			S.msg = "Tidak ada balasan server untuk penjualan"
			S.cooldownUntil = os.clock() + OPT.SellFailCooldown
		elseif result.ok then
			S.inPlaceOk = true
			S.farUntil = 0
			S.lastSale = result
			S.msg = ("Terjual %s ikan (%s)"):format(tostring(result.count), tostring(result.total))
			S.cooldownUntil = os.clock() + OPT.SellCooldown
		elseif result.why == "far" then
			S.inPlaceOk = false
			S.farUntil = os.clock() + OPT.FarCooldown
			local rt = getRoot()
			S.farPos = rt and rt.Position or nil
			S.cooldownUntil = os.clock() + OPT.SellCooldown
			S.msg = "Teleport ke Mang Lupi..."
			if S.allowTeleport then S.pendingTeleport = true end
		else
			S.msg = "Jual ditolak: " .. tostring(result.why)
			S.cooldownUntil = os.clock() + OPT.SellFailCooldown
		end
	end)
	if not ok then lastErr = "sellInPlace: " .. tostring(err); S.errCount += 1 end
	S.sellBusy = false
	if S.pendingTeleport then
		S.pendingTeleport = false
		task.spawn(sellTeleport)
	end
end

local function sellTick()
	-- catat lokasi saat berdiri di dekat penjual (cadangan untuk mode teleport)
	if atSeller() and not S.tripBusy then -- posisi bawah tanah tidak boleh tercatat
		local root = getRoot()
		if root then S.sellerSeen = root.CFrame end
	end
	if not S.sellOn or S.sellBusy or S.tripBusy then return end
	local now = os.clock()
	if now < S.cooldownUntil or now - S.lastTrip < OPT.SellCooldown then return end
	if now < S.farUntil and S.farPos then
		-- sudah berpindah jauh sejak ditolak 'far': boleh dicoba lagi
		local rt = getRoot()
		if rt and (rt.Position - S.farPos).Magnitude > OPT.FarMoveRetry then S.farUntil = 0 end
	end
	if now < S.farUntil and not atSeller() and not S.allowTeleport then return end -- 'far' tanpa izin teleport: tunggu
	S.threshold = math.clamp(S.wanted, 1, maxBag()) -- ikut berubah bila kapasitas tas berubah
	local totalFish = #bagList()
	local sellableFish = #sellableList()
	if shouldSell(totalFish, sellableFish, S.threshold) then
		task.spawn(sellInPlace)
	end
end

-- ===== GUI (memakai komponen hub) =====
local Theme = UI.theme
local toggleRefreshers = {}
local function addToggle(card, text, get, set)
	toggleRefreshers[#toggleRefreshers + 1] = UI.toggle(card, text, get, function()
		task.spawn(safe, text, set, not get()) -- handler game bisa menunggu lama; tampilan tidak ikut tertahan
	end)
end
local function addButton(card, text, kind, fn)
	return UI.button(card, text, kind, function() safe(text, fn) end)
end

local mainCard = UI.card(page, "AUTO PANCING")
addToggle(mainCard, "Auto pancing", function() return S.fishOn end, setFish)

-- ----- ISI TAS (hanya tampilan; logika jual tidak membaca bagian ini) -----
local INV_REFRESH = 0.15 -- detik
local function inventoryStats(list)
	local st = { slots = #list, favorite = 0, sellable = 0, rarity = {} }
	for _, e in ipairs(list) do
		local f = e.fish
		if f then
			if f.favorite then st.favorite += 1 else st.sellable += 1 end
			local r = rarityOf(f)
			if r then st.rarity[r] = (st.rarity[r] or 0) + 1 end
		end
	end
	st.other = st.slots - st.favorite - st.sellable
	return st
end

local bagCard = UI.card(page, "ISI TAS  •  LIVE")
local function box(height, color)
	local f = UI.place(bagCard, UI.make("Frame", {
		Size = UDim2.new(1, 0, 0, height), BackgroundColor3 = color or Theme.white, BorderSizePixel = 0,
		BackgroundTransparency = color and 0 or 1,
	}, nil))
	if color then UI.corner(f, 8) end
	return f
end
local headRow = box(30)
local countLabel = UI.label(headRow, { Size = UDim2.new(1, -70, 1, 0), Text = "0 / 0", TextSize = 22, Font = Enum.Font.GothamBlack })
local percentPill = UI.label(headRow, {
	Position = UDim2.new(1, -60, 0, 4), Size = UDim2.fromOffset(60, 22), Text = "0%", Font = Enum.Font.GothamBold,
	BackgroundTransparency = 0, BackgroundColor3 = Theme.yellowSoft, TextXAlignment = Enum.TextXAlignment.Center,
})
UI.corner(percentPill, 11)
local track = box(12, Theme.yellowSoft)
local fill = UI.make("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = Theme.yellow, BorderSizePixel = 0 }, track)
UI.corner(fill, 8)
local marker = UI.make("Frame", {
	AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0, 0.5), Size = UDim2.new(0, 3, 1, 6),
	BackgroundColor3 = Theme.text, BorderSizePixel = 0, ZIndex = 3,
}, track)
local targetLabel = UI.label(box(16), { Size = UDim2.fromScale(1, 1), Text = "", TextSize = 11, TextColor3 = Theme.textMuted })
local chipRow = box(40)
local function chip(x, title)
	local f = UI.make("Frame", {
		Position = UDim2.new(x, x > 0 and 3 or 0, 0, 0), Size = UDim2.new(0.5, -3, 1, 0), BackgroundColor3 = Theme.cream,
		BorderSizePixel = 0,
	}, chipRow)
	UI.corner(f, 8)
	UI.stroke(f)
	UI.label(f, { Position = UDim2.fromOffset(8, 3), Size = UDim2.new(1, -16, 0, 13), Text = title, TextSize = 10, TextColor3 = Theme.textMuted })
	return UI.label(f, { Position = UDim2.fromOffset(8, 17), Size = UDim2.new(1, -16, 0, 19), Text = "0", TextSize = 16, Font = Enum.Font.GothamBlack })
end
local sellableValue = chip(0, "BISA DIJUAL")
local favoriteValue = chip(0.5, "★ FAVORIT")
local rarityRows = {}
for _, r in ipairs(S.rarities) do
	local row = box(20, Theme.cream)
	local bar = UI.make("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = Theme.yellowSoft, BorderSizePixel = 0 }, row)
	UI.corner(bar, 8)
	UI.label(row, { Position = UDim2.fromOffset(8, 0), Size = UDim2.new(1, -60, 1, 0), Text = r.name, TextSize = 11, ZIndex = 2 })
	local value = UI.label(row, {
		Position = UDim2.new(1, -52, 0, 0), Size = UDim2.fromOffset(44, 20), Text = "0", TextSize = 11, ZIndex = 2,
		Font = Enum.Font.GothamBold, TextXAlignment = Enum.TextXAlignment.Right,
	})
	row.Visible = false
	rarityRows[r.name] = { row = row, bar = bar, value = value }
end
local emptyLabel = UI.label(box(18), { Size = UDim2.fromScale(1, 1), Text = "Belum ada ikan di tas", TextSize = 11, TextColor3 = Theme.textMuted })

local lastBagView
local function refreshBag()
	local st = inventoryStats(bagList())
	local max = maxBag()
	local target = math.clamp(S.wanted, 1, max)
	local key = { st.slots, max, target, tostring(S.sellOn), st.favorite, st.sellable }
	for _, r in ipairs(S.rarities) do key[#key + 1] = st.rarity[r.name] or 0 end
	key = table.concat(key, ",")
	if key == lastBagView then return end
	lastBagView = key
	local ratio = math.clamp(st.slots / max, 0, 1)
	local full = st.slots >= max
	countLabel.Text = ("%d / %d"):format(st.slots, max)
	countLabel.TextColor3 = full and Theme.danger or Theme.text
	percentPill.Text = full and "PENUH" or (math.floor(ratio * 100) .. "%")
	percentPill.BackgroundColor3 = full and Theme.dangerSoft or Theme.yellowSoft
	UI.tween(fill, 0.45, { Size = UDim2.fromScale(ratio, 1) })
	fill.BackgroundColor3 = full and Theme.danger or Theme.yellow
	marker.Position = UDim2.fromScale(target / max, 0.5)
	marker.Visible = S.sellOn
	if not S.sellOn then
		targetLabel.Text = "Auto jual mati"
	elseif st.slots >= target then
		targetLabel.Text = ("Batas jual %d tercapai"):format(target)
	else
		targetLabel.Text = ("Jual otomatis di %d (kurang %d)"):format(target, target - st.slots)
	end
	sellableValue.Text = tostring(st.sellable)
	favoriteValue.Text = tostring(st.favorite) .. (st.other > 0 and ("  (+" .. st.other .. " lain)") or "")
	for name, ui in pairs(rarityRows) do
		local n = st.rarity[name] or 0
		ui.row.Visible = n > 0
		ui.value.Text = tostring(n)
		UI.tween(ui.bar, 0.45, { Size = UDim2.fromScale(st.slots > 0 and n / st.slots or 0, 1) })
	end
	emptyLabel.Parent.Visible = st.slots == 0
	S.counts = st.rarity
	safe("rarity", S.refreshRarity or function() end)
end
local nextBagRefresh = 0
connect(RunService.Heartbeat, function()
	if not S.alive or os.clock() < nextBagRefresh then return end
	nextBagRefresh = os.clock() + INV_REFRESH
	safe("tas", refreshBag)
end)
safe("tas", refreshBag)

-- ===== gerbang role: untuk Basic, modul Auto Favorit & Auto Jual TIDAK PERNAH
-- dibangun (tidak ada toggle, tidak ada loop baca threshold, tidak ada tombol
-- jual manual). Auto Pancing di atas sama sekali tidak digerbangi. =====
local refreshRarity, refreshThr
if Role.limited then
	UI.lockNotice(page, "FAVORIT & JUAL TERKUNCI")
	S.favOn, S.sellOn = false, false
	refreshRarity = function() end
	refreshThr = function() end
	S.refreshRarity = refreshRarity
else
-- ----- AUTO FAVORIT -----
local favCard = UI.card(page, "AUTO FAVORIT")
addToggle(favCard, "Auto favorit", function() return S.favOn end, function(v) S.favOn = v end)
local dropOpen = false
local dropBtn = UI.place(favCard, UI.rawButton(nil, "", UDim2.new(1, 0, 0, 34), "plain"))
local dropList = UI.place(favCard, UI.make("Frame", {
	Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = Theme.cream,
	BorderSizePixel = 0, Visible = false,
}, nil))
UI.corner(dropList, 8)
UI.padding(dropList, 4, 4)
UI.make("UIListLayout", { Padding = UDim.new(0, 3), SortOrder = Enum.SortOrder.LayoutOrder }, dropList)
local rarityButtons = {}
function refreshRarity()
	local picked = {}
	for _, r in ipairs(S.rarities) do
		local on = S.selected[r.name] == true
		if on then picked[#picked + 1] = r.name end
		local b = rarityButtons[r.name]
		if b then
			b.Text = (on and "  ☑  " or "  ☐  ") .. r.name .. "  (" .. (S.counts and S.counts[r.name] or 0) .. ")"
			b.BackgroundColor3 = on and Theme.yellow or Theme.white
			b.TextColor3 = on and Theme.onAccent or Theme.text
		end
	end
	local label = #picked == 0 and "belum dipilih" or (#picked <= 2 and table.concat(picked, ", ") or (#picked .. " dipilih"))
	dropBtn.Text = "Rarity: " .. label .. (dropOpen and "  ▲" or "  ▼")
end
for i, r in ipairs(S.rarities) do
	local b = UI.rawButton(dropList, "", UDim2.new(1, 0, 0, 28), "plain")
	b.LayoutOrder = i
	b.TextXAlignment = Enum.TextXAlignment.Left
	rarityButtons[r.name] = b
	connect(b.Activated, function()
		S.selected[r.name] = not S.selected[r.name] or nil
		safe("rarity", refreshRarity)
	end)
end
if #S.rarities == 0 then
	UI.label(dropList, { Size = UDim2.new(1, 0, 0, 28), Text = "Daftar rarity tidak terbaca", TextColor3 = Theme.danger })
end
connect(dropBtn.Activated, function()
	dropOpen = not dropOpen
	dropList.Visible = dropOpen
	safe("rarity", refreshRarity)
end)
S.refreshRarity = refreshRarity
refreshRarity()
addButton(favCard, "★ Favorit sekarang", "soft", function()
	local n = favoritePass()
	S.msg = "Favorit: " .. n .. " ikan dikirim"
end)

-- ----- AUTO JUAL -----
local sellCard = UI.card(page, "AUTO JUAL")
addToggle(sellCard, "Auto jual", function() return S.sellOn end, function(v) S.sellOn = v end)
local thrRow = UI.place(sellCard, UI.make("Frame", { Size = UDim2.new(1, 0, 0, 36), BackgroundColor3 = Theme.cream, BorderSizePixel = 0 }, nil))
UI.corner(thrRow, 8)
local thrLabel = UI.label(thrRow, { Position = UDim2.fromOffset(10, 0), Size = UDim2.new(1, -90, 1, 0), Text = "" })
local thrBox = UI.make("TextBox", {
	Position = UDim2.new(1, -74, 0, 4), Size = UDim2.fromOffset(70, 28), BackgroundColor3 = Theme.white,
	TextColor3 = Theme.text, Text = tostring(S.threshold), PlaceholderText = "jumlah", TextSize = 14,
	Font = Enum.Font.GothamBold, BorderSizePixel = 0, ClearTextOnFocus = false,
}, thrRow)
UI.corner(thrBox, 8)
UI.stroke(thrBox, Theme.yellowDeep, 1)
local thrEditing = false
function refreshThr()
	local max = maxBag()
	S.threshold = math.clamp(S.wanted, 1, max)
	thrLabel.Text = ("Jual saat tas berisi (maks %d)"):format(max)
	if not thrEditing then thrBox.Text = tostring(S.threshold) end
end
connect(thrBox.Focused, function() thrEditing = true end)
connect(thrBox.FocusLost, function()
	thrEditing = false
	safe("input", function()
		local n = parseThreshold(thrBox.Text, maxBag())
		if n then S.wanted = n else S.msg = "Isi angka 1 sampai " .. maxBag() end
		refreshThr()
	end)
end)
refreshThr()
addButton(sellCard, "Jual sekarang", "yellow", function() task.spawn(sellInPlace) end)
end

-- ===== loop utama =====

-- ===== worker terpisah + supervisor (satu kegagalan tidak mematikan fitur lain) =====
local workers = {}
local function spawnWorker(w)
	w.beat = os.clock()
	w.thread = task.spawn(function()
		while S.alive and w.gen == w.myGen do
			w.beat = os.clock()
			w.runs += 1
			safe(w.name, w.fn)
			task.wait(w.interval)
		end
	end)
end
local function addWorker(name, interval, fn)
	local w = { name = name, interval = interval, fn = fn, runs = 0, gen = 0 }
	w.myGen = 0
	workers[name] = w
	spawnWorker(w)
	return w
end
local function restartWorker(w)
	w.gen += 1                       -- thread lama berhenti sendiri di iterasi berikutnya
	w.myGen = w.gen
	if w.thread and task.cancel then pcall(task.cancel, w.thread) end
	spawnWorker(w)
end

local function counts()
	local c = {}
	for _, e in ipairs(bagList()) do
		if e.fish then
			local r = rarityOf(e.fish)
			if r then c[r] = (c[r] or 0) + 1 end
		end
	end
	S.counts = c
end
env.FishAutoWorkers = workers
-- gerbang role, lapis kedua: untuk Basic, loop fav/jual tidak pernah dijadwalkan
-- sama sekali, terlepas dari nilai S.favOn/S.sellOn kapan pun itu diubah.
if not Role.limited then
	addWorker("fav", OPT.TickSecs, function()
		if S.favOn then favoritePass() end
	end)
end
addWorker("fish", OPT.TickSecs, fishTick)
if not Role.limited then
	addWorker("sell", 1, sellTick)
end
addWorker("ui", OPT.TickSecs, function()
	safe("counts", counts)
	for _, refresh in ipairs(toggleRefreshers) do safe("toggle", refresh) end
	safe("rarity", refreshRarity)
	safe("thr", refreshThr)
	if S.msg ~= S.loggedMsg then -- tanpa kotak status: pesan jual/kursi tetap bisa dibaca di console
		S.loggedMsg = S.msg
		print("[FishAuto] " .. S.msg)
	end
	UI.setBadge(S.fishOn and "● Auto pancing ON" or nil)
end)
addWorker("supervisor", 2, function()
	for name, w in pairs(workers) do
		if name ~= "supervisor" and S.alive then
			local dead = w.thread and coroutine.status(w.thread) == "dead"
			if dead or os.clock() - w.beat > OPT.WorkerTimeout then restartWorker(w) end
		end
	end
end)

-- ===== cleanup (satu jalur) =====
env.FishAutoCleanup = function()
	if not S.alive then return end
	S.alive = false
	for _, c in ipairs(connections) do pcall(function() c:Disconnect() end) end
	pcall(function() RunService:UnbindFromRenderStep("FishAutoPerfect") end)
	S.fightActive = false
	if S.fishOn then pcall(autoOn, false) end
	if S.goHome then pcall(S.goHome) end -- ditutup saat masih di bawah tanah
	releaseLock()
	if Service and origAutoState then Service.autoState = origAutoState end
	if FightDriver and origFightStart then FightDriver.start = origFightStart end
	for _, restore in ipairs(Cast.restores) do pcall(restore) end
	env.FishAutoCleanup = nil
	env.FishAutoWorkers = nil
end
S.msg = "Siap."
return true
end

-- ===================================================================
-- FITUR LABIRIN
-- Seed labirin sekarang memakai kunci rahasia server, jadi labirin TIDAK
-- bisa dibuat ulang di klien. Peta dibangun dari sel yang dikirim server
-- (paket "seen"), ditambah jejak jalan pemain.
-- ===================================================================
local function startMaze(UI, page)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UIS = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")
local Lighting = game:GetService("Lighting")

local lp = Players.LocalPlayer
local env = (getgenv and getgenv()) or _G

-- ===== gerbang role: untuk selain Premium/Owner, modul Labirin TIDAK PERNAH dibangun =====
if Role.tier ~= "Premium" and Role.tier ~= "Owner" then
	UI.lockNotice(page, "LABIRIN TERKUNCI")
	return true
end

-- ===== bersihkan instance lama (script ini dan script versi pertama) =====
if env.MazeNavCleanup then pcall(env.MazeNavCleanup) end
if env.MazeHelperCleanup then pcall(env.MazeHelperCleanup) end
do
	local function destroyNamed(parent, name)
		pcall(function()
			local x = parent and parent:FindFirstChild(name)
			if x then x:Destroy() end
		end)
	end
	destroyNamed(Workspace, "MazeHelperTrail")
	destroyNamed(Workspace, "MazeNav")
	local roots = {}
	pcall(function() if gethui then roots[#roots + 1] = gethui() end end)
	pcall(function() roots[#roots + 1] = game:GetService("CoreGui") end)
	pcall(function() roots[#roots + 1] = lp:FindFirstChild("PlayerGui") end)
	for _, r in ipairs(roots) do
		destroyNamed(r, "MazeHelperGui")
		destroyNamed(r, "MazeNavGui")
	end
end

local OPT = {
	MapSmall = 170, MapLarge = 320,
	ShowFootprints = false, -- true: sel yang sudah dilewati ditandai di minimap
	HeadBehind = 0.5, -- bagian sel di belakang pusat sel yang masih boleh jadi awal jalur
	ZoomStart = 3,
	ThirdZoom = 12,
	ScanSecs = 3, -- jeda antar pencarian data peta game lewat getgc (hanya sampai ketemu)
	BrightAmbient = Color3.fromRGB(215, 215, 225),
	PathColor = Color3.fromRGB(0, 255, 255),
	VisitedColor = Color3.fromRGB(255, 196, 0),
	MarkColor = Color3.fromRGB(255, 60, 60),
	ExitColor = Color3.fromRGB(80, 255, 120),
	PocongColor = Color3.fromRGB(255, 40, 40),
	PlayerColor = Color3.fromRGB(255, 255, 255),
	ChaseColor = Color3.fromRGB(255, 204, 0), -- jalur ke pemain yang disusul (kuning); jalur utama tetap biru
	PocongWarn = 40, -- stud
}

-- ===== modul game (dibaca langsung, jadi ukuran/origin selalu mengikuti build) =====
local Cfg, Rules, Sight, loadError
do
	local ok, err = pcall(function()
		local shared = ReplicatedStorage:WaitForChild("Shared", 10)
		local data = shared:WaitForChild("Data", 10)
		local modules = shared:WaitForChild("Modules", 10)
		Cfg = require(data:WaitForChild("Maze", 10))
		Rules = require(modules:WaitForChild("MazeRules", 10))
		Sight = require(modules:WaitForChild("MazeSight", 10))
	end)
	if not ok or not (Cfg and Rules and Sight) then loadError = tostring(err or "modul tidak lengkap") end
end
if loadError then
	pcall(function()
		game:GetService("StarterGui"):SetCore("SendNotification",
			{ Title = "MazeNav", Text = "Gagal memuat modul game: " .. loadError, Duration = 10 })
	end)
	return
end

-- BRAIN-BEGIN (logika murni: peta yang diketahui dan pencarian jalur)
local function makeBrain(Rules, Sight, Cfg)
	local B = {}
	local SIZE = Cfg.SIZE
	local COUNT = SIZE * SIZE
	local DIRS = { { -1, 0, 1 }, { 1, 0, 2 }, { 0, -1, 4 }, { 0, 1, 8 } } -- sama dengan Sight.SIDE
	local UNKNOWN_COST = 3
	local DEPTH_BIAS = 0.5 -- seberapa kuat jelajah mengutamakan sel yang jauh dari pintu

	function B.idx(x, y) return x + y * SIZE + 1 end
	function B.xy(i) return (i - 1) % SIZE, (i - 1) // SIZE end
	function B.edgeKey(a, b)
		local lo, hi = math.min(a, b), math.max(a, b)
		return lo * 2 + ((hi - lo == 1) and 0 or 1)
	end
	local function step(i, d)
		local x, y = B.xy(i)
		local nx, ny = x + d[1], y + d[2]
		if nx < 0 or ny < 0 or nx >= SIZE or ny >= SIZE then return nil end
		return B.idx(nx, ny)
	end

	function B.new()
		return { edge = {}, solid = {}, cell = {}, things = {}, version = 0, cells = 0, dirty = {} }
	end

	-- solid = berasal dari data server; jejak pemain tidak boleh menimpanya.
	-- Mengembalikan false bila data server bertentangan dengan data server sebelumnya (labirin lain).
	function B.setEdge(map, a, b, open, fromServer)
		local k = B.edgeKey(a, b)
		if map.solid[k] and not fromServer then return true end
		local old = map.edge[k]
		local conflict = fromServer and map.solid[k] and old ~= open
		if old ~= open then
			map.edge[k] = open
			map.dirty[k] = true
			map.version += 1
		end
		if fromServer then map.solid[k] = true end
		return not conflict
	end

	function B.learnCell(map, i, sides)
		if type(i) ~= "number" or i < 1 or i > COUNT or i % 1 ~= 0 then return true end
		local fine = true
		for _, d in DIRS do
			local n = step(i, d)
			if n and not B.setEdge(map, i, n, bit32.btest(sides, d[3]), true) then fine = false end
		end
		if not map.cell[i] then
			map.cell[i] = true
			map.cells += 1
			map.version += 1
		end
		return fine
	end

	function B.addThing(map, kind, cell)
		if type(kind) ~= "number" or type(cell) ~= "number" or cell < 1 or cell > COUNT then return end
		if map.things[kind] ~= cell then
			map.things[kind] = cell
			map.version += 1
		end
	end

	-- view = { maze, known } milik game (MazeSight.view)
	function B.learnView(map, view, things)
		local fine = true
		for i, v in view.known do
			if v == true and not map.cell[i] then
				local x, y = B.xy(i)
				if not B.learnCell(map, i, Sight.sides(view.maze, x, y)) then fine = false end
			end
		end
		if things then
			for _, t in things do B.addThing(map, t.kind, t.cell) end
		end
		return fine
	end

	-- BFS hanya lewat bukaan yang sudah pasti
	function B.flood(map, from)
		local dist, prev, queue = { [from] = 0 }, {}, { from }
		local head = 1
		while head <= #queue do
			local i = queue[head]
			head += 1
			for _, d in DIRS do
				local n = step(i, d)
				if n and dist[n] == nil and map.edge[B.edgeKey(i, n)] == true then
					dist[n], prev[n] = dist[i] + 1, i
					queue[#queue + 1] = n
				end
			end
		end
		return dist, prev, queue
	end

	local function unwind(prev, from, to)
		local path = { to }
		while path[#path] ~= from do path[#path + 1] = prev[path[#path]] end
		local out = {}
		for i = #path, 1, -1 do out[#out + 1] = path[i] end
		return out
	end

	-- rute optimis: sisi belum diketahui dianggap bisa dilewati dengan biaya lebih mahal
	function B.hopeful(map, from, goal)
		local cost, prev, done = { [from] = 0 }, {}, {}
		local buckets, level, pending = { [0] = { from } }, 0, 1
		while pending > 0 do
			local list = buckets[level]
			if list then
				local n = 1
				while n <= #list do
					local i = list[n]
					n += 1
					pending -= 1
					if not done[i] and cost[i] == level then
						done[i] = true
						if i == goal then return unwind(prev, from, goal) end
						for _, d in DIRS do
							local j = step(i, d)
							if j then
								local e = map.edge[B.edgeKey(i, j)]
								if e ~= false then
									local c = level + (e and 1 or UNKNOWN_COST)
									if cost[j] == nil or c < cost[j] then
										cost[j], prev[j] = c, i
										buckets[c] = buckets[c] or {}
										table.insert(buckets[c], j)
										pending += 1
									end
								end
							end
						end
					end
				end
				buckets[level] = nil
			end
			level += 1
		end
		return nil
	end

	-- Hasil: { path = {idx...}, complete = bool, mode = "exact"|"toward"|"explore"|"none", frontier = idx? }
	-- path HANYA berisi bukaan yang sudah pasti, jadi garisnya tidak pernah menembus dinding.
	function B.plan(map, from, goal, keep)
		local dist, prev, order = B.flood(map, from)
		if goal then
			if dist[goal] then
				return { path = unwind(prev, from, goal), complete = true, mode = "exact" }
			end
			local guess = B.hopeful(map, from, goal)
			if guess then
				local path = { from }
				for k = 2, #guess do
					if map.edge[B.edgeKey(guess[k - 1], guess[k])] ~= true then break end
					path[#path + 1] = guess[k]
				end
				return { path = path, complete = false, mode = "toward", remain = #guess - #path }
			end
		end
		-- jelajah: sel tepi terdekat, diutamakan yang makin jauh dari pintu (exit = titik terjauh dari pintu)
		local depth = B.flood(map, B.idx(Cfg.DOOR.x, Cfg.DOOR.y))
		local best, bestScore, keepScore
		for _, i in order do
			-- server baru mengirim isi sel (termasuk bola) setelah sel itu terlihat
			if i ~= from and not map.cell[i] then
				local score = dist[i] - DEPTH_BIAS * (depth[i] or 0)
				if i == keep then keepScore = score end
				if not bestScore or score < bestScore then best, bestScore = i, score end
			end
		end
		if keepScore and keepScore <= bestScore + 6 then best = keep end
		if not best then return { path = { from }, complete = false, mode = "none" } end
		return { path = unwind(prev, from, best), complete = false, mode = "explore", frontier = best }
	end

	-- daftar sel -> titik belok saja (untuk digambar)
	function B.corners(path)
		local pts = {}
		for k, i in ipairs(path) do
			local keep = k == 1 or k == #path
			if not keep then keep = (i - path[k - 1]) ~= (path[k + 1] - i) end
			if keep then
				local x, y = B.xy(i)
				pts[#pts + 1] = { x = x, y = y }
			end
		end
		return pts
	end

	-- wadah peta milik MazeServiceClient: { [round % 256] = { view, things, slices } }
	function B.isRecord(r)
		if type(r) ~= "table" then return false end
		local view = rawget(r, "view")
		if type(view) ~= "table" or type(rawget(r, "things")) ~= "table" or type(rawget(r, "slices")) ~= "table" then
			return false
		end
		local maze = rawget(view, "maze")
		return type(rawget(view, "known")) == "table" and type(maze) == "table" and rawget(maze, "size") == SIZE
	end
	function B.isContainer(t)
		local k, v = next(t)
		if type(k) ~= "number" or k < 0 or k > 255 or k % 1 ~= 0 then return false end
		return B.isRecord(v)
	end
	-- hanya ronde berjalan: tabel ronde lama tidak boleh masuk ke peta baru
	function B.pickRecord(container, round)
		local r = rawget(container, round % 256)
		return B.isRecord(r) and r or nil
	end

	-- paket "seen" mentah; ditolak bila panjang/ronde tidak cocok persis
	function B.readPacket(buf, round)
		local ok, msg = pcall(Sight.unpack, buf)
		if not ok or not msg then return nil end
		if msg.tag ~= round % 256 then return nil end
		local okP, again = pcall(Sight.pack, msg)
		if not okP or buffer.len(again) ~= buffer.len(buf) then return nil end
		return msg
	end

	return B
end
-- BRAIN-END

local Brain = makeBrain(Rules, Sight, Cfg)
local O = Cfg.ORIGIN
local SIZE, PITCH, WALL = Cfg.SIZE, Cfg.PITCH, Cfg.WALL
local TOTAL = SIZE * PITCH + WALL

local function cellCenter(cx, cy)
	local half = WALL + (PITCH - WALL) / 2
	return cx * PITCH + half, cy * PITCH + half
end

-- kind bola: 0 = bola EXIT, 1.. = indeks Cfg.SPIRITS (dari claimBall di MazeServiceClient)
local TARGETS = { { name = "EXIT", kind = 0, color = OPT.ExitColor } }
for i, def in ipairs(Cfg.SPIRITS) do
	TARGETS[#TARGETS + 1] = { name = def.name, kind = i, color = def.core }
end

-- ===== state =====
local S = {
	alive = true, map = Brain.new(), round = nil,
	targetIdx = 1, cell = nil, plan = nil, planKey = nil, keep = nil, hintPts = nil, head = nil,
	visited = {}, marks = {}, beacons = {}, beaconKey = nil,
	lastErr = nil, early = {},
	container = nil, lastScan = -1e9, scans = 0, packets = 0, hookCalls = 0, remoteName = nil,
	chase = nil, chaseList = {}, chaseLines = {}, chaseHead = nil, chasePts = nil, chaseKey = nil, statusExtra = 0,
	last = {}, -- sel terakhir tiap pemain: { i, t }
	pocongs = {}, nearestPocong = nil,
}
local opt = {
	nav = false, -- sakelar utama: semua fitur navigasi diam sampai dinyalakan
	minimap = true, big = false, follow = true, path = true, pocong = true,
	beacons = true, learnOthers = true, bright = false, third = false,
}
local zoom = OPT.ZoomStart
local connections = {}
local cleanup

local function connect(sig, fn)
	local c = sig:Connect(fn)
	connections[#connections + 1] = c
	return c
end
local function safe(name, fn, ...)
	local ok, e = pcall(fn, ...)
	if not ok then S.lastErr = name .. ": " .. tostring(e) end
	return ok
end
local function getRoot()
	local ch = lp.Character
	return ch and ch:FindFirstChild("HumanoidRootPart")
end
local function nowRound()
	return Rules.round(Workspace:GetServerTimeNow())
end

-- ===== folder 3D (hanya terlihat di klien Anda) =====
local navFolder = Instance.new("Folder")
navFolder.Name = "MazeNav"
navFolder.Parent = Workspace
local function subFolder(name)
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = navFolder
	return f
end
local pathFolder, markFolder, beaconFolder = subFolder("Path"), subFolder("Marks"), subFolder("Beacons")
local chaseFolder, tagFolder = subFolder("Chase"), subFolder("Tags")

-- ===== GUI =====
local Theme = UI.theme
local function make(class, props, parent)
	local i = Instance.new(class)
	for k, v in pairs(props) do i[k] = v end
	i.Parent = parent
	return i
end
local gui = UI.gui

local function makeDraggable(handle, target)
	local dragInput, dragStart, startPos
	connect(handle.InputBegan, function(input)
		local t = input.UserInputType
		if t == Enum.UserInputType.Touch or t == Enum.UserInputType.MouseButton1 then
			dragInput, dragStart, startPos = input, input.Position, target.Position
		end
	end)
	connect(UIS.InputChanged, function(input)
		if not dragInput then return end
		local mouse = dragInput.UserInputType == Enum.UserInputType.MouseButton1
			and input.UserInputType == Enum.UserInputType.MouseMovement
		if input == dragInput or mouse then
			local d = input.Position - dragStart
			target.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
		end
	end)
	connect(UIS.InputEnded, function(input)
		if dragInput and (input == dragInput or (dragInput.UserInputType == Enum.UserInputType.MouseButton1
			and input.UserInputType == Enum.UserInputType.MouseButton1)) then
			dragInput = nil
		end
	end)
end

-- Minimap: kartu berisi judul (bisa digeser), holder (peta, clip) dan statusBar di bawahnya
local MAP_HEAD, MAP_PAD, STATUS_H = 26, 6, 66
local mapPx = OPT.MapSmall
local mapBox = make("Frame", {
	Size = UDim2.fromOffset(mapPx + MAP_PAD * 2, MAP_HEAD + mapPx + STATUS_H + MAP_PAD), AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -8, 0, 56), BackgroundColor3 = Theme.white, BorderSizePixel = 0, Active = true, ZIndex = 10,
}, gui)
UI.corner(mapBox, 12)
UI.stroke(mapBox, Theme.yellowDeep, 2)
local mapHead = make("TextLabel", {
	Position = UDim2.fromOffset(MAP_PAD, 3), Size = UDim2.new(1, -MAP_PAD * 2, 0, MAP_HEAD - 6),
	BackgroundColor3 = Theme.yellow, BorderSizePixel = 0, Text = "🧭 PETA LABIRIN", TextSize = 11,
	Font = Enum.Font.GothamBlack, TextColor3 = Theme.onAccent, Active = true,
}, mapBox)
UI.corner(mapHead, 7)
local holder = make("Frame", {
	Position = UDim2.fromOffset(MAP_PAD, MAP_HEAD), Size = UDim2.fromOffset(mapPx, mapPx), BackgroundColor3 = Theme.mapBg,
	BorderSizePixel = 0, ClipsDescendants = true, Active = true,
}, mapBox)
UI.stroke(holder, Theme.line, 1)
local statusBar = make("TextLabel", {
	Position = UDim2.fromOffset(MAP_PAD, MAP_HEAD + mapPx + 4), Size = UDim2.fromOffset(mapPx, STATUS_H - 2),
	BackgroundColor3 = Theme.yellowSoft, BorderSizePixel = 0,
	TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top,
	TextSize = 11, Font = Enum.Font.GothamMedium, TextColor3 = Theme.text, Text = "...",
}, mapBox)
UI.corner(statusBar, 8)
UI.padding(statusBar, 6, 3)
makeDraggable(holder, mapBox)
makeDraggable(mapHead, mapBox)

local world = make("Frame", {
	Size = UDim2.fromOffset(mapPx, mapPx), Position = UDim2.fromOffset(0, 0), BackgroundTransparency = 1,
}, holder)
local function layer(z)
	return make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = z }, world)
end
local layerWalls, layerVisited, layerPath, layerMarks, layerPoi, layerPocong =
	layer(1), layer(2), layer(3), layer(4), layer(5), layer(6)
local layerChase, layerPlayers = layer(3), layer(7)
local playerMark = make("TextLabel", {
	Size = UDim2.fromOffset(18, 18), AnchorPoint = Vector2.new(0.5, 0.5), BackgroundTransparency = 1,
	Text = "▲", TextSize = 18, Font = Enum.Font.GothamBold, TextColor3 = Theme.mapPlayer,
	TextStrokeColor3 = Theme.snow, TextStrokeTransparency = 0, ZIndex = 10,
}, world)

local function rect(parent, cx, cz, sx, sz, color, transp)
	return make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(cx / TOTAL, cz / TOTAL),
		Size = UDim2.fromScale(sx / TOTAL, sz / TOTAL), BackgroundColor3 = color,
		BackgroundTransparency = transp or 0, BorderSizePixel = 0,
	}, parent)
end
local function pip(parent, cx, cz, px, color, round)
	local f = make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(cx / TOTAL, cz / TOTAL),
		Size = UDim2.fromOffset(px, px), BackgroundColor3 = color, BorderSizePixel = 0,
	}, parent)
	make("UICorner", { CornerRadius = round and UDim.new(1, 0) or UDim.new(0, 2) }, f)
	make("UIStroke", { Color = Theme.onAccent, Thickness = 1 }, f) -- agar warna terang tetap terlihat di peta putih
	return f
end
local function clearLayer(l) for _, c in ipairs(l:GetChildren()) do c:Destroy() end end

-- ===== dinding di minimap: hanya yang sudah diketahui, diperbarui bertahap =====
local wallFrames = {}
local function drawBorder()
	local full = SIZE * PITCH + WALL
	local half = WALL / 2
	rect(layerWalls, full / 2, half, full, WALL, Theme.mapWall)
	rect(layerWalls, full / 2, full - half, full, WALL, Theme.mapWall)
	rect(layerWalls, half, full / 2, WALL, full, Theme.mapWall)
	local before = Cfg.DOOR.y * PITCH + WALL
	local after = (Cfg.DOOR.y + 1) * PITCH
	rect(layerWalls, full - half, before / 2, WALL, before, Theme.mapWall)
	rect(layerWalls, full - half, (after + full) / 2, WALL, full - after, Theme.mapWall)
	local dx, dz = cellCenter(Cfg.DOOR.x, Cfg.DOOR.y)
	pip(layerWalls, dx, dz, 8, Theme.mapDoor, false)
end
local function clearWalls()
	clearLayer(layerWalls)
	wallFrames = {}
	drawBorder()
end
local function updateWalls()
	local map = S.map
	local made = 0
	for k in map.dirty do
		local lo, vertical = k // 2, k % 2 == 1
		local x, y = Brain.xy(lo)
		local open = map.edge[k]
		if open == false and not wallFrames[k] then
			if vertical then
				wallFrames[k] = rect(layerWalls, x * PITCH + (PITCH + WALL) / 2, (y + 1) * PITCH + WALL / 2, PITCH + WALL, WALL, Theme.mapWall)
			else
				wallFrames[k] = rect(layerWalls, (x + 1) * PITCH + WALL / 2, y * PITCH + (PITCH + WALL) / 2, WALL, PITCH + WALL, Theme.mapWall)
			end
			made += 1
		elseif open == true and wallFrames[k] then
			wallFrames[k]:Destroy()
			wallFrames[k] = nil
		end
		map.dirty[k] = nil
		if made >= 200 then break end
	end
end

-- ===== jalur, jejak, tanda =====
-- awal segmen pertama = proyeksi pemain pada segmen itu, sehingga bagian di belakang kaki hilang
local function headStart(ax, az, bx, bz, px, pz, behind)
	local dx, dz = bx - ax, bz - az
	local len = math.sqrt(dx * dx + dz * dz)
	if len < 1e-6 then return ax, az end
	local t = ((px - ax) * dx + (pz - az) * dz) / len
	t = math.clamp(t, -behind, len)
	return ax + dx / len * t, az + dz / len * t
end

local PATH_T = 4.5
local function placeHead(h, sx, sz)
	local bx, bz = h.bx, h.bz
	local len = math.abs(bx - sx) + math.abs(bz - sz)
	local ux, uz = 0, 0
	if len > 1e-6 then ux, uz = (bx - sx) / len, (bz - sz) / len end
	-- ujung depan dilebihkan agar sudut tersambung; ujung belakang tidak
	local T = h.t or PATH_T
	local cx, cz = (sx + bx + ux * T / 2) / 2, (sz + bz + uz * T / 2) / 2
	local wide, tall = T, T
	if ux ~= 0 then wide = len + T / 2 elseif uz ~= 0 then tall = len + T / 2 end
	h.frame.Position = UDim2.fromScale(cx / TOTAL, cz / TOTAL)
	h.frame.Size = UDim2.fromScale(wide / TOTAL, tall / TOTAL)
	local wa = Vector3.new(O.X + sx, h.wb.Y, O.Z + sz)
	local d = h.wb - wa
	local visible = d.Magnitude > 0.2
	h.frame.Visible = visible
	h.part.Transparency = visible and 0 or 1
	if visible then
		h.part.Size = Vector3.new(0.45, 0.06, d.Magnitude + 0.2)
		h.part.CFrame = CFrame.lookAt((wa + h.wb) / 2, h.wb)
	end
end
local function trim(h, root)
	if not h or not root then return end
	local sx, sz = headStart(h.ax, h.az, h.bx, h.bz, root.Position.X - O.X, root.Position.Z - O.Z, h.behind)
	placeHead(h, sx, sz)
end

-- menggambar satu rute (minimap + lantai); mengembalikan segmen pertama
local function drawRoute(pts, mapLayer, folder, mapColor, partColor, lift, thick)
	local head
	for i = 1, #pts - 1 do
		local a, b = pts[i], pts[i + 1]
		local ax, az = cellCenter(a.x, a.y)
		local bx, bz = cellCenter(b.x, b.y)
		local frame = rect(mapLayer, (ax + bx) / 2, (az + bz) / 2, math.abs(bx - ax) + thick, math.abs(bz - az) + thick, mapColor)
		local wa = Rules.cellPosition(a.x, a.y) + Vector3.new(0, lift, 0)
		local wb = Rules.cellPosition(b.x, b.y) + Vector3.new(0, lift, 0)
		local d = wb - wa
		if d.Magnitude > 0.01 then
			local part = make("Part", {
				Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false,
				Material = Enum.Material.Neon, Color = partColor,
				Size = Vector3.new(0.45, 0.06, d.Magnitude + 0.45), CFrame = CFrame.lookAt((wa + wb) / 2, wb),
			}, folder)
			if i == 1 then
				head = { frame = frame, part = part, ax = ax, az = az, bx = bx, bz = bz, wb = wb, behind = PITCH * OPT.HeadBehind, t = thick }
			end
		end
	end
	return head
end

local function drawPath(pts)
	pathFolder:ClearAllChildren()
	clearLayer(layerPath)
	S.head = nil
	if not opt.path or not pts then return end
	S.head = drawRoute(pts, layerPath, pathFolder, Theme.mapPath, OPT.PathColor, 0.08, PATH_T)
end

local function markVisited(idx, cx, cy)
	if S.visited[idx] then return end
	local lx, lz = cellCenter(cx, cy)
	S.visited[idx] = rect(layerVisited, lx, lz, 6, 6, OPT.VisitedColor, 0.4)
end

local function toggleMark()
	if not S.cell then return end
	local idx = Brain.idx(S.cell.x, S.cell.y)
	local m = S.marks[idx]
	if m then
		m.frame:Destroy(); m.part:Destroy(); S.marks[idx] = nil
		return
	end
	local lx, lz = cellCenter(S.cell.x, S.cell.y)
	local frame = pip(layerMarks, lx, lz, 9, OPT.MarkColor, false)
	local part = make("Part", {
		Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false,
		Material = Enum.Material.Neon, Color = OPT.MarkColor, Size = Vector3.new(1.2, 5, 1.2),
		Position = Rules.cellPosition(S.cell.x, S.cell.y) + Vector3.new(0, 2.5, 0),
	}, markFolder)
	S.marks[idx] = { frame = frame, part = part }
end

-- ===== susul pemain lain di labirin (jalur kuning, terpisah dari jalur utama biru) =====
local CHASE_T, CHASE_EXTRA = 3, 28
local chaseMark = pip(world, 0, 0, 11, OPT.ChaseColor, true) -- posisi pemain yang disusul di minimap
chaseMark.ZIndex = 8
chaseMark.Visible = false
local refreshChaseUi -- diisi di bagian GUI

local function playerName(p)
	return (p.DisplayName ~= nil and p.DisplayName ~= "") and p.DisplayName or p.Name
end

local function setStatusExtra(extra)
	if S.statusExtra == extra then return end
	S.statusExtra = extra
	mapBox.Size = UDim2.fromOffset(mapPx + MAP_PAD * 2, MAP_HEAD + mapPx + STATUS_H + MAP_PAD + extra)
	statusBar.Size = UDim2.fromOffset(mapPx, STATUS_H - 2 + extra)
end

-- pemain lain yang sedang berada di dalam labirin (sel terbaca oleh Rules.cellAt)
local function playersInMaze()
	local out = {}
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= lp then
			local ch = p.Character
			local hrp = ch and ch:FindFirstChild("HumanoidRootPart")
			local hum = ch and ch:FindFirstChildOfClass("Humanoid")
			if hrp and not (hum and hum.Health <= 0) then
				local cx, cy = Rules.cellAt(hrp.Position)
				if cx then out[#out + 1] = { player = p, name = playerName(p), x = cx, y = cy, pos = hrp.Position, root = hrp } end
			end
		end
	end
	table.sort(out, function(a, b) return a.name:lower() < b.name:lower() end)
	return out
end

local function clearChasePath()
	chaseFolder:ClearAllChildren()
	clearLayer(layerChase)
	S.chaseHead, S.chasePts, S.chaseKey = nil, nil, nil
end

-- ketuk: MATI -> pemain 1 -> pemain 2 -> ... -> MATI (hanya pemain yang sedang di labirin)
local function chaseCycle()
	local list = S.chaseList or {}
	local idx = 0
	for i, e in ipairs(list) do
		if e.player == S.chase then idx = i end
	end
	if #list == 0 then
		S.chase = nil
	elseif S.chase == nil or idx == 0 then
		S.chase = list[1].player
	elseif idx >= #list then
		S.chase = nil
	else
		S.chase = list[idx + 1].player
	end
	clearChasePath()
	chaseMark.Visible = false
	if S.chase == nil then setStatusExtra(0) end
	if refreshChaseUi then refreshChaseUi() end
end

-- ===== penanda 3D menembus dinding (bola dan pemain) =====
local function billboard(parent, name, color, adornee, height)
	local bb = make("BillboardGui", {
		Name = name, Size = UDim2.fromOffset(130, 40), AlwaysOnTop = true, Adornee = adornee,
		StudsOffsetWorldSpace = Vector3.new(0, height, 0), Enabled = opt.beacons,
	}, parent)
	local text = make("TextLabel", {
		Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Font = Enum.Font.GothamBold, TextSize = 13,
		TextColor3 = color, TextStrokeTransparency = 0.2, Text = name,
	}, bb)
	return bb, text
end

local function clearBeacons()
	beaconFolder:ClearAllChildren()
	clearLayer(layerPoi)
	S.beacons, S.beaconKey = {}, nil
end
local function syncBeacons()
	local key = ""
	for _, t in ipairs(TARGETS) do key ..= ":" .. tostring(S.map.things[t.kind] or 0) end
	if key == S.beaconKey then return end
	clearBeacons()
	S.beaconKey = key
	for i, t in ipairs(TARGETS) do
		local cell = S.map.things[t.kind]
		if cell then
			local x, y = Brain.xy(cell)
			local part = make("Part", {
				Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false,
				Transparency = 1, Size = Vector3.new(0.2, 0.2, 0.2),
				Position = Rules.cellPosition(x, y) + Vector3.new(0, Cfg.BALL_UP, 0),
			}, beaconFolder)
			local gui_, text = billboard(part, t.name, t.color, part, 1.5)
			local lx, lz = cellCenter(x, y)
			pip(layerPoi, lx, lz, 11, t.color, true)
			S.beacons[i] = { part = part, gui = gui_, label = text }
		end
	end
end

local playerViews = {} -- [Player] = { dot, gui, label }
local function dropPlayerView(p)
	local v = playerViews[p]
	if v then
		v.dot:Destroy(); v.gui:Destroy()
		playerViews[p] = nil
	end
end
local function syncPlayers(list, root)
	local seen = {}
	for _, e in ipairs(list) do
		seen[e.player] = true
		local v = playerViews[e.player]
		if v and v.root ~= e.root then dropPlayerView(e.player); v = nil end
		if not v then
			local gui_, text = billboard(tagFolder, e.name, OPT.PlayerColor, e.root, 3.5)
			v = { dot = pip(layerPlayers, 0, 0, 8, OPT.PlayerColor, true), gui = gui_, label = text, root = e.root }
			playerViews[e.player] = v
		end
		v.dot.Position = UDim2.fromScale((e.pos.X - O.X) / TOTAL, (e.pos.Z - O.Z) / TOTAL)
		v.label.Text = ("%s\n%d st"):format(e.name, math.floor((e.pos - root.Position).Magnitude))
	end
	for p in pairs(playerViews) do
		if not seen[p] then dropPlayerView(p) end
	end
end

-- ===== pocong: folder Workspace.MazePocong (modul Pocongs), posisi = part "Root". Hanya dibaca. =====
-- Game melepas model dari folder bila pocong lebih jauh dari Cfg.POCONG_NEAR stud.
local function stepPocongs(root)
	local folder = Workspace:FindFirstChild("MazePocong")
	local nearest
	local live = {}
	for _, m in ipairs(folder and folder:GetChildren() or {}) do
		local body = m:FindFirstChild("Root")
		if body and Rules.outside(body.Position) == nil then
			live[m] = true
			local dot = S.pocongs[m]
			if not dot then
				dot = pip(layerPocong, 0, 0, 9, OPT.PocongColor, true)
				S.pocongs[m] = dot
			end
			dot.Position = UDim2.fromScale((body.Position.X - O.X) / TOTAL, (body.Position.Z - O.Z) / TOTAL)
			local dx, dz = body.Position.X - root.Position.X, body.Position.Z - root.Position.Z
			local d = math.sqrt(dx * dx + dz * dz)
			if not nearest or d < nearest then nearest = d end
		end
	end
	for m, dot in pairs(S.pocongs) do
		if not live[m] then
			dot:Destroy()
			S.pocongs[m] = nil
		end
	end
	S.nearestPocong = opt.pocong and nearest or nil
end

-- ===== bola: folder Workspace.MazeOrbs (modul Orbs), nama model "Orb" / judul spirit =====
local ORB_KIND = { Orb = 0 }
for i, def in ipairs(Cfg.SPIRITS) do ORB_KIND[def.title] = i end
local function readOrbs()
	-- beberapa detik setelah shift, model ronde lama bisa masih ada
	if Workspace:GetServerTimeNow() - S.round * Cfg.ROUND < 5 then return end
	local folder = Workspace:FindFirstChild("MazeOrbs")
	if not folder then return end
	for _, m in ipairs(folder:GetChildren()) do
		local kind = ORB_KIND[m.Name]
		if kind then
			local cx, cy = Rules.cellAt(m:GetPivot().Position)
			if cx then Brain.addThing(S.map, kind, Brain.idx(cx, cy)) end
		end
	end
end

-- ===== sumber data peta =====
local function resetKnowledge()
	S.map = Brain.new()
	S.cell, S.plan, S.planKey, S.keep, S.hintPts, S.head, S.hint = nil, nil, nil, nil, nil, nil, nil
	S.last = {}
	for _, f in pairs(S.visited) do f:Destroy() end
	for _, m in pairs(S.marks) do m.frame:Destroy(); m.part:Destroy() end
	S.visited, S.marks = {}, {}
	pathFolder:ClearAllChildren()
	clearLayer(layerPath)
	clearChasePath()
	clearBeacons()
	clearWalls()
end

-- paket yang sama bisa datang lewat hook dan remote; menerapkannya dua kali tidak mengubah apa pun
local function applyPacket(msg)
	local fine = true
	for i, cell in ipairs(msg.cells) do
		if not Brain.learnCell(S.map, cell, msg.sides[i]) then fine = false end
	end
	for _, t in ipairs(msg.things) do Brain.addThing(S.map, t.kind, t.cell) end
	S.packets += 1
	return fine
end
local function checkRound()
	local r = nowRound()
	if r ~= S.round then
		S.round = r
		resetKnowledge()
		for _, msg in ipairs(S.early) do
			if msg.tag == r % 256 then applyPacket(msg) end
		end
		S.early = {}
	end
end
local function onBuffer(buf)
	if typeof(buf) ~= "buffer" then return false end
	checkRound()
	local msg = Brain.readPacket(buf, S.round)
	if not msg then
		-- server bisa mengirim ronde berikutnya sebelum jam shift: simpan dulu
		local early = Brain.readPacket(buf, S.round + 1)
		if early and #S.early < 64 then S.early[#S.early + 1] = early end
		return early ~= nil
	end
	if not applyPacket(msg) then
		resetKnowledge()
		applyPacket(msg)
	end
	return true
end

-- jalur resmi dari server (trail/guide): sel berurutan = bukaan pasti
local function onServerPath(round, cells)
	checkRound()
	if round ~= S.round or type(cells) ~= "table" then return end
	for k = 2, #cells do
		local a, b = cells[k - 1], cells[k]
		if type(a) == "number" and type(b) == "number" then
			local ax, ay = Brain.xy(a)
			local bx, by = Brain.xy(b)
			if math.abs(ax - bx) + math.abs(ay - by) == 1 then Brain.setEdge(S.map, a, b, true, true) end
		end
	end
	-- ujung jalur server = arah EXIT; dipakai sebagai tujuan selama bola belum terlihat
	local last = cells[#cells]
	if type(last) == "number" and last >= 1 and last <= SIZE * SIZE and last % 1 == 0 then
		S.hint = last
		S.map.version += 1
	end
end

local hooked, service = {}, nil
local function hookService()
	local m = ReplicatedStorage:FindFirstChild("MazeServiceClient", true)
	if not (m and m:IsA("ModuleScript")) then return end
	local ok, svc = pcall(require, m)
	if not ok or type(svc) ~= "table" then return end
	service = svc
	local function wrap(name, observe)
		local orig = rawget(svc, name)
		if type(orig) ~= "function" then return end
		local mine = function(self, ...)
			if S.alive then
				S.hookCalls += 1
				safe("hook " .. name, observe, ...)
			end
			return orig(self, ...)
		end
		svc[name] = mine
		hooked[#hooked + 1] = { name = name, orig = orig, mine = mine }
	end
	wrap("seen", onBuffer)
	wrap("trail", function(round, first, rest)
		if type(rest) ~= "table" then return end
		local cells = table.clone(rest)
		table.insert(cells, 1, first)
		onServerPath(round, cells)
	end)
	wrap("guide", function(on, round, cells)
		if on == true then onServerPath(round, cells) end
	end)
end

local listened = {}
local function listenRemote(r)
	if listened[r] or not (r:IsA("RemoteEvent") or r.ClassName == "UnreliableRemoteEvent") then return end
	listened[r] = true
	connect(r.OnClientEvent, function(...)
		for i = 1, select("#", ...) do
			local a = select(i, ...)
			local found = false
			if typeof(a) == "buffer" then
				found = onBuffer(a)
			elseif type(a) == "table" then
				for _, v in pairs(a) do
					if typeof(v) == "buffer" and onBuffer(v) then found = true end
				end
			end
			if found then S.remoteName = r.Name end
		end
	end)
end

-- cadangan utama bila script dijalankan di tengah permainan: ambil tabel peta yang sudah dipegang game
local function findContainer()
	if not getgc then return end
	S.scans += 1
	local ok, all = pcall(getgc, true)
	if not ok or type(all) ~= "table" then return end
	for _, t in ipairs(all) do
		if type(t) == "table" then
			local good, is = pcall(Brain.isContainer, t)
			if good and is then
				S.container = t
				return
			end
		end
	end
end

local function readContainer()
	if not S.container then
		if os.clock() - S.lastScan >= OPT.ScanSecs then
			S.lastScan = os.clock()
			findContainer()
		end
		if not S.container then return end
	end
	local record = Brain.pickRecord(S.container, S.round)
	if record and not Brain.learnView(S.map, record.view, record.things) then
		resetKnowledge()
		Brain.learnView(S.map, record.view, record.things)
	end
end

-- jejak: pindah ke sel tetangga = tidak ada dinding di antaranya
local function sampleWalker(p, pos)
	local cx, cy = Rules.cellAt(pos)
	local height = pos.Y - O.Y
	if not cx or height < 0 or height > 8 then
		S.last[p] = nil
		return
	end
	local i, now = Brain.idx(cx, cy), os.clock()
	local prev = S.last[p]
	if prev and prev.i ~= i and now - prev.t < 0.4 then
		local px, py = Brain.xy(prev.i)
		if math.abs(px - cx) + math.abs(py - cy) == 1 then Brain.setEdge(S.map, prev.i, i, true, false) end
	end
	S.last[p] = { i = i, t = now }
end
local function sampleTrails()
	local root = getRoot()
	if root then sampleWalker(lp, root.Position) end
	if not opt.learnOthers then return end
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= lp then
			local ch = p.Character
			local hrp = ch and ch:FindFirstChild("HumanoidRootPart")
			if hrp then sampleWalker(p, hrp.Position) end
		end
	end
end

-- ===== kamera dan cahaya =====
local thirdSaved
local function applyThird(on)
	if on then
		thirdSaved = thirdSaved or { mode = lp.CameraMode, min = lp.CameraMinZoomDistance, max = lp.CameraMaxZoomDistance }
		lp.CameraMode = Enum.CameraMode.Classic
		lp.CameraMaxZoomDistance = 40
		lp.CameraMinZoomDistance = OPT.ThirdZoom
	elseif thirdSaved then
		lp.CameraMinZoomDistance = thirdSaved.min
		lp.CameraMaxZoomDistance = thirdSaved.max
		-- jangan kembalikan ke LockFirstPerson yang disimpan saat di dalam labirin
		lp.CameraMode = (thirdSaved.mode == Enum.CameraMode.LockFirstPerson) and Enum.CameraMode.Classic or thirdSaved.mode
		thirdSaved = nil
	end
end

local lightSaved
local function applyBright(on)
	local atm = Lighting:FindFirstChildOfClass("Atmosphere")
	if on then
		if not lightSaved then
			lightSaved = {
				Ambient = Lighting.Ambient, OutdoorAmbient = Lighting.OutdoorAmbient, Brightness = Lighting.Brightness,
				FogStart = Lighting.FogStart, FogEnd = Lighting.FogEnd,
				atm = atm, density = atm and atm.Density,
			}
		end
		Lighting.Ambient = OPT.BrightAmbient
		Lighting.OutdoorAmbient = OPT.BrightAmbient
		Lighting.Brightness = 2
		Lighting.FogStart = 1e5
		Lighting.FogEnd = 1e6
		if atm then atm.Density = 0 end
	elseif lightSaved then
		Lighting.Ambient = lightSaved.Ambient
		Lighting.OutdoorAmbient = lightSaved.OutdoorAmbient
		Lighting.Brightness = lightSaved.Brightness
		Lighting.FogStart = lightSaved.FogStart
		Lighting.FogEnd = lightSaved.FogEnd
		if lightSaved.atm and lightSaved.atm.Parent and lightSaved.density then
			lightSaved.atm.Density = lightSaved.density
		end
		lightSaved = nil
	end
end

-- ===== panel kontrol (tab Labirin) =====
local function addButton(card, text, kind, fn)
	return UI.button(card, text, kind, function() safe(text, fn) end)
end
local function addToggle(card, text, key, onChange)
	UI.toggle(card, text, function() return opt[key] end, function()
		opt[key] = not opt[key]
		if onChange then task.spawn(safe, text, onChange, opt[key]) end
	end)
end

local targetButton, targetDot
local function refreshTargetButton()
	local t = TARGETS[S.targetIdx]
	targetButton.Text = "Target: " .. t.name .. "  (ketuk ganti)"
	targetDot.BackgroundColor3 = t.color
end
local function setMapSize()
	mapPx = opt.big and OPT.MapLarge or OPT.MapSmall
	mapBox.Size = UDim2.fromOffset(mapPx + MAP_PAD * 2, MAP_HEAD + mapPx + STATUS_H + MAP_PAD + S.statusExtra)
	holder.Size = UDim2.fromOffset(mapPx, mapPx)
	statusBar.Position = UDim2.fromOffset(MAP_PAD, MAP_HEAD + mapPx + 4)
	statusBar.Size = UDim2.fromOffset(mapPx, STATUS_H - 2 + S.statusExtra)
	S.lastU, S.lastZoom = nil, nil
end
local function forceRoute()
	S.planKey, S.keep = nil, nil
end
-- sakelar utama: mati = tidak ada minimap, jalur, maupun penanda. Peta yang sudah dipelajari tetap disimpan.
local function setNav(on)
	if on then
		forceRoute()
		S.lastScan, S.lastU = -1e9, nil
	else
		drawPath(nil)
		clearChasePath()
		clearBeacons()
		for p in pairs(playerViews) do dropPlayerView(p) end
		chaseMark.Visible = false
	end
	mapBox.Visible = on and opt.minimap
end
mapBox.Visible = false
UI.connect(mapBox:GetPropertyChangedSignal("Visible"), function()
	if mapBox.Visible then UI.fx.pop(mapBox, 0.5, 0.4) end
end)

local navCard = UI.card(page, "NAVIGASI")
addToggle(navCard, "Navigasi Labirin", "nav", setNav)
targetButton = addButton(navCard, "Target", "yellow", function()
	S.targetIdx = S.targetIdx % #TARGETS + 1
	refreshTargetButton()
	forceRoute()
end)
targetDot = make("Frame", { Position = UDim2.new(0, 10, 0.5, -7), Size = UDim2.fromOffset(14, 14), BorderSizePixel = 0 }, targetButton)
UI.corner(targetDot, 7)
UI.stroke(targetDot, Theme.text, 1)
addToggle(navCard, "Jalur ke target", "path", function() forceRoute() end)
addToggle(navCard, "Penanda Bola/Pemain", "beacons", function(on)
	for _, b in pairs(S.beacons) do b.gui.Enabled = on end
	for _, v in pairs(playerViews) do v.gui.Enabled = on end
end)
addToggle(navCard, "Radar Pocong", "pocong", function(on)
	layerPocong.Visible = on
end)
addToggle(navCard, "Pelajari jejak pemain lain", "learnOthers")
addButton(navCard, "📍 Tandai / hapus buntu di sini", "soft", toggleMark)

local chaseCard = UI.card(page, "SUSUL PEMAIN")
local chaseButton = addButton(chaseCard, "Susul pemain", "yellow", function() chaseCycle() end)
local chaseSwatch = make("Frame", {
	Position = UDim2.new(0, 10, 0.5, -7), Size = UDim2.fromOffset(14, 14), BackgroundColor3 = OPT.ChaseColor, BorderSizePixel = 0,
}, chaseButton)
UI.corner(chaseSwatch, 7)
UI.stroke(chaseSwatch, Theme.text, 1)
local chaseInfo = UI.status(chaseCard, 74)
refreshChaseUi = function()
	local list = S.chaseList or {}
	local txt
	if not opt.nav then
		txt = "Susul pemain (nyalakan Navigasi dulu)"
	elseif S.chase then
		txt = "Susul: " .. playerName(S.chase) .. "  (ketuk ganti)"
	elseif #list == 0 then
		txt = "Susul pemain (tidak ada pemain lain di labirin)"
	else
		txt = ("Susul pemain: MATI  (%d pemain di labirin, ketuk pilih)"):format(#list)
	end
	if chaseButton.Text ~= txt then chaseButton.Text = txt end
	local info
	if #list == 0 then
		info = "Pemain di labirin: tidak ada."
	else
		local rows = { "Pemain di labirin:" }
		for i, e in ipairs(list) do
			if i > 3 then rows[#rows + 1] = ("+%d lainnya"):format(#list - 3) break end
			local steps = e.steps and (tostring(e.steps) .. " langkah") or "jalur belum lengkap"
			rows[#rows + 1] = ("%s%s — %s"):format(e.player == S.chase and "🟡 " or "• ", e.name, steps)
		end
		info = table.concat(rows, "\n")
	end
	if chaseInfo.Text ~= info then chaseInfo.Text = info end
end
refreshChaseUi()

local mapCard = UI.card(page, "PETA")
addToggle(mapCard, "Minimap", "minimap", function(on) mapBox.Visible = on and opt.nav end)
addToggle(mapCard, "Peta besar", "big", setMapSize)
addToggle(mapCard, "Ikuti pemain", "follow", function() S.lastU = nil end)

local viewCard = UI.card(page, "PANDANGAN")
addToggle(viewCard, "Third person", "third", applyThird)
addToggle(viewCard, "Terang (kurangi gelap/kabut)", "bright", applyBright)

local diagCard = UI.card(page, "DIAGNOSA")
local diagBox
addButton(diagCard, "Salin laporan diagnosa", "soft", function()
	local count = 0
	for _ in pairs(S.pocongs) do count += 1 end
	local things = {}
	for kind, cell in pairs(S.map.things) do
		local x, y = Brain.xy(cell)
		things[#things + 1] = ("kind %d @ %d,%d"):format(kind, x, y)
	end
	local report = table.concat({
		("getgc: %s, pindai %d, tabel game %s"):format(getgc and "ada" or "TIDAK ADA", S.scans, S.container and "ketemu" or "belum"),
		("hook MazeServiceClient: %d fungsi, dipanggil %d"):format(#hooked, S.hookCalls),
		("paket seen: %d, remote: %s"):format(S.packets, tostring(S.remoteName)),
		("sel diketahui: %d, pocong: %d"):format(S.map.cells, count),
		"petunjuk jalur server: " .. (S.hint and "pernah diterima" or "belum"),
		"bola: " .. (#things > 0 and table.concat(things, "; ") or "belum ada"),
		"error: " .. tostring(S.lastErr),
	}, "\n")
	diagBox.Text = report
	if setclipboard then pcall(setclipboard, report) end
end)
diagBox = UI.status(diagCard, 96)
diagBox.Text = "Tekan tombol saat di dalam labirin bila ada yang tidak muncul."
refreshTargetButton()

-- ===== loop: peta (cepat), sel/jalur/status (sedang) =====
local function hintText(pts, root)
	if not pts or #pts < 2 then return "" end
	local a, b = pts[1], pts[2]
	local dx, dy = b.x - a.x, b.y - a.y
	local n = math.abs(dx) + math.abs(dy)
	if n == 0 then return "sudah di target" end
	local sx = dx > 0 and 1 or (dx < 0 and -1 or 0)
	local sy = dy > 0 and 1 or (dy < 0 and -1 or 0)
	local look = root.CFrame.LookVector
	local len = math.sqrt(look.X * look.X + look.Z * look.Z)
	if len < 1e-3 then return "" end
	local lx, lz = look.X / len, look.Z / len
	local ang = math.deg(math.atan2(lx * sy - lz * sx, lx * sx + lz * sy)) -- + = kanan (Z ke selatan)
	local dir
	if math.abs(ang) <= 30 then dir = "LURUS"
	elseif ang > 30 and ang <= 150 then dir = "belok KANAN"
	elseif ang < -30 and ang >= -150 then dir = "belok KIRI"
	else dir = "PUTAR BALIK" end
	return ("%s, %d sel"):format(dir, n)
end

local function chaseStep(root, myIdx)
	S.chaseList = playersInMaze()
	if S.chase and S.chase.Parent == nil then S.chase = nil end -- pemain keluar dari game
	local lines = {}
	S.chaseLines = lines
	local dist = myIdx and Brain.flood(S.map, myIdx)
	local sel
	for _, e in ipairs(S.chaseList) do
		if dist then e.steps = dist[Brain.idx(e.x, e.y)] end
		if e.player == S.chase then sel = e end
	end
	if sel and myIdx then
		local goal = Brain.idx(sel.x, sel.y)
		local key = myIdx .. ":" .. goal .. ":" .. S.map.version
		if S.chaseKey ~= key then
			local plan = Brain.plan(S.map, myIdx, goal)
			clearChasePath()
			S.chaseKey = key
			S.chasePts = Brain.corners(plan.path)
			S.chaseComplete = plan.complete
			S.chaseHead = drawRoute(S.chasePts, layerChase, chaseFolder, OPT.ChaseColor, OPT.ChaseColor, 0.16, CHASE_T)
			trim(S.chaseHead, root)
		end
		chaseMark.Position = UDim2.fromScale((sel.pos.X - O.X) / TOTAL, (sel.pos.Z - O.Z) / TOTAL)
		chaseMark.Visible = true
		lines[1] = ("🟡 %s: %s"):format(sel.name, sel.steps and (sel.steps .. " langkah") or "jalur sebagian")
		lines[2] = hintText(S.chasePts, root)
	else
		if S.chasePts or S.chaseKey then clearChasePath() end
		chaseMark.Visible = false
		if S.chase then lines[1] = "🟡 " .. playerName(S.chase) .. ": tidak di labirin" end
	end
	setStatusExtra(S.chase and CHASE_EXTRA or 0)
	refreshChaseUi()
end

local function fast()
	checkRound()
	sampleTrails()
	local root = getRoot()
	if not root then return end
	trim(S.head, root)
	trim(S.chaseHead, root)
	stepPocongs(root)
	if not opt.minimap then return end
	local u, v = (root.Position.X - O.X) / TOTAL, (root.Position.Z - O.Z) / TOTAL
	local look = root.CFrame.LookVector
	playerMark.Position = UDim2.fromScale(u, v)
	playerMark.Rotation = math.deg(math.atan2(look.X, -look.Z))
	if opt.follow then
		if S.lastU ~= u or S.lastV ~= v or S.lastZoom ~= zoom or S.lastFollow ~= true then
			local w = mapPx * zoom
			if S.lastZoom ~= zoom or S.lastFollow ~= true then world.Size = UDim2.fromOffset(w, w) end
			world.Position = UDim2.fromOffset(mapPx / 2 - u * w, mapPx / 2 - v * w)
			S.lastU, S.lastV, S.lastZoom, S.lastFollow = u, v, zoom, true
		end
	elseif S.lastFollow ~= false or S.lastU == nil then
		world.Size = UDim2.fromOffset(mapPx, mapPx)
		world.Position = UDim2.fromOffset(0, 0)
		S.lastU, S.lastV, S.lastFollow = 0, 0, false
	end
end

local function medium()
	local root = getRoot()
	local cx, cy
	if root then cx, cy = Rules.cellAt(root.Position) end
	if not cx then
		S.cell = nil
		drawPath(nil)
		S.planKey = nil
		clearChasePath()
		chaseMark.Visible = false
		statusBar.Text = "Di luar labirin" .. (S.lastErr and ("\nERR " .. S.lastErr) or "")
		return
	end
	local myIdx = Brain.idx(cx, cy)
	S.cell = { x = cx, y = cy }
	if OPT.ShowFootprints then markVisited(myIdx, cx, cy) end
	safe("data", readContainer)
	safe("bola", readOrbs)
	updateWalls()
	syncBeacons()
	local target = TARGETS[S.targetIdx]
	local goal = S.map.things[target.kind]
	local viaHint = false
	if not goal and target.kind == 0 and S.hint and not S.map.cell[S.hint] then
		goal, viaHint = S.hint, true
	end
	local key = myIdx .. ":" .. S.map.version .. ":" .. S.targetIdx
	if key ~= S.planKey then
		S.planKey = key
		local plan = Brain.plan(S.map, myIdx, goal, S.keep)
		S.plan, S.keep = plan, plan.frontier
		S.hintPts = Brain.corners(plan.path)
		drawPath(S.hintPts)
		trim(S.head, root)
	end
	for i, b in pairs(S.beacons) do
		local d = (root.Position - b.part.Position).Magnitude
		b.label.Text = ("%s%s\n%d st"):format(i == S.targetIdx and "▶ " or "", TARGETS[i].name, math.floor(d))
	end
	chaseStep(root, myIdx)
	syncPlayers(S.chaseList, root)
	-- status
	local lines = {}
	local plan = S.plan
	if viaHint and #plan.path > 1 then
		lines[1] = ("⭐ Petunjuk jalur dari game: %d langkah"):format(#plan.path - 1)
	elseif S.map.cells == 0 then
		lines[1] = "⚠ Data peta server belum diterima"
	elseif plan.mode == "exact" then
		lines[1] = ("▶ %s: %d langkah"):format(target.name, #plan.path - 1)
	elseif plan.mode == "toward" then
		lines[1] = ("▶ %s terlihat, jalur belum lengkap"):format(target.name)
	elseif plan.mode == "explore" then
		lines[1] = ("🔎 Mencari %s: jelajah %d langkah"):format(target.name, #plan.path - 1)
	else
		lines[1] = ("%s tidak ditemukan di area ini"):format(target.name)
	end
	lines[2] = hintText(S.hintPts, root)
	for _, cl in ipairs(S.chaseLines) do lines[#lines + 1] = cl end
	local shiftIn = (S.round + 1) * Cfg.ROUND - Workspace:GetServerTimeNow()
	local l3 = ("Peta %d%% | Shift %s"):format(math.floor(S.map.cells * 100 / (SIZE * SIZE)), Rules.clock(math.max(0, shiftIn)))
	if S.nearestPocong then
		l3 = l3 .. ((S.nearestPocong < OPT.PocongWarn) and (" | ⚠ POCONG " .. math.floor(S.nearestPocong) .. " st")
			or (" | pocong " .. math.floor(S.nearestPocong) .. " st"))
	end
	lines[#lines + 1] = l3
	if S.lastErr then lines[#lines + 1] = "ERR " .. S.lastErr end
	statusBar.Text = table.concat(lines, "\n")
end

-- ===== sambungan dipasang sejak awal agar paket tidak terlewat walau navigasi belum dinyalakan =====
clearWalls()
S.round = nowRound()
safe("hook", hookService)
safe("remote", function()
	for _, d in ipairs(ReplicatedStorage:GetDescendants()) do listenRemote(d) end
	connect(ReplicatedStorage.DescendantAdded, function(d) safe("remote", listenRemote, d) end)
end)
connect(Players.PlayerRemoving, function(p)
	S.last[p] = nil
	dropPlayerView(p)
end)

task.spawn(function()
	local lastMed, lastSlow = 0, 0
	while S.alive do
		local now = os.clock()
		if opt.nav then
			safe("fast", fast)
			if now - lastMed >= 0.2 then safe("medium", medium); lastMed = now end
		end
		if now - lastSlow >= 1 then
			lastSlow = now
			if opt.third then safe("third", applyThird, true) end
		end
		if opt.bright then safe("bright", applyBright, true) end
		task.wait(0.1)
	end
end)

-- ===== cleanup (satu jalur untuk semua) =====
cleanup = function()
	if not S.alive then return end
	S.alive = false
	for _, c in ipairs(connections) do pcall(function() c:Disconnect() end) end
	for _, h in ipairs(hooked) do
		-- kembalikan hanya bila belum ditimpa pihak lain
		if rawget(service, h.name) == h.mine then service[h.name] = h.orig end
	end
	pcall(applyThird, false)
	pcall(applyBright, false)
	pcall(function() navFolder:Destroy() end)
	pcall(function() mapBox:Destroy() end)
	env.MazeNavCleanup = nil
end
env.MazeNavCleanup = cleanup
return true
end

-- ===================================================================
-- FITUR HUNTING (khusus Premium/Owner)
-- ESP hewan, aim assist kamera dengan prediksi gerak, prioritas bidik
-- (crosshair / hewan termahal), crosshair, dan hitbox besar bawaan.
-- ===================================================================
local function startHunting(UI, page)
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local lp = Players.LocalPlayer
local env = (getgenv and getgenv()) or _G

-- ===== gerbang role: untuk selain Premium/Owner, modul Hunting TIDAK PERNAH dibangun =====
if Role.tier ~= "Premium" and Role.tier ~= "Owner" then
	UI.lockNotice(page, "HUNTING TERKUNCI")
	return true
end

-- bersihkan instance lama (modul ini dan script Hunting terpisah versi sebelumnya)
if env.HuntCleanup then pcall(env.HuntCleanup) end
if env.RitmadaHunt and env.RitmadaHunt.unload then pcall(env.RitmadaHunt.unload) end

local Theme = UI.theme
local camera = workspace.CurrentCamera

-- ===================== pengaturan tetap =====================
local HITBOX_SCALE = 8.0 -- selalu aktif; 1.0 = mati. Hanya mengubah ukuran kotak hit di data game sisi klien.
local AIM_FOV = 60 -- derajat (lebar penuh kerucut bidik); hewan di luar kerucut ini tidak pernah dipilih
local CFG = {
	espOn = false, espMaxDist = 600,
	aimOn = false,
	priority = "crosshair", -- "crosshair" = terdekat ke crosshair, "price" = hewan termahal di dalam kerucut bidik
	onlyWhileAiming = true,
	aimPower = 1.0, -- hanya dipakai bila garis busur game tidak terbaca (asumsi lemparan penuh)
	aimAlpha = 1.0, -- 1 = langsung pasang (tidak mewarisi goyangan kamera game)
	stabilize = true, -- titik awal lemparan diperkirakan dari badan karakter, lalu dihaluskan
	useBias = true, -- pakai selisih titik awal yang diukur dari lemparan asli Anda
	lead = 0.0,
}

-- ===================== data game =====================
-- Salinan nilai dari Hunting.luau; hanya dipakai bila require() gagal.
local FALLBACK = {
	SPECIES = {
		{ id = "Quail", name = "Quail", hp = 1, loot = "QuailFeather", walk = 3, run = 20, color = Color3.fromRGB(176, 140, 96) },
		{ id = "Junglefowl", name = "Junglefowl", hp = 1, loot = "JunglefowlFeather", walk = 3, run = 18, color = Color3.fromRGB(196, 72, 40) },
		{ id = "Civet", name = "Civet", hp = 1, loot = "LuwakBeans", walk = 4, run = 18, color = Color3.fromRGB(110, 98, 86) },
		{ id = "Monitor", name = "Monitor Lizard", hp = 2, loot = "MonitorScale", walk = 3, run = 12, color = Color3.fromRGB(78, 92, 60) },
		{ id = "Boar", name = "Wild Boar", hp = 2, loot = "BoarTusk", walk = 4, run = 22, color = Color3.fromRGB(84, 64, 52) },
		{ id = "Cemani", name = "Ayam Cemani", hp = 2, loot = "BlackFeather", walk = 3, run = 20, color = Color3.fromRGB(24, 24, 28) },
		{ id = "BigTusk", name = "Big Tusk Boar", hp = 4, loot = "GiantTusk", walk = 4, run = 22, color = Color3.fromRGB(60, 44, 36) },
		{ id = "KijangKencana", name = "Kijang Kencana", hp = 6, loot = "GoldenAntler", walk = 5, run = 30, legend = true, color = Color3.fromRGB(232, 182, 64) },
	},
	LOOT = { { id = "QuailFeather", price = 100 }, { id = "JunglefowlFeather", price = 200 }, { id = "LuwakBeans", price = 450 },
		{ id = "MonitorScale", price = 550 }, { id = "BoarTusk", price = 900 }, { id = "BlackFeather", price = 3000 },
		{ id = "GiantTusk", price = 6000 }, { id = "GoldenAntler", price = 250000 } },
	WEAPONS = {
		HuntingSpear = { damage = 1, charge = 0.7, gravity = 45, lift = 4, life = 1.6, speed = { 40, 85 } },
		Slingshot = { damage = 1, charge = 0.6, gravity = 35, lift = 2, life = 1, speed = { 55, 115 } },
	},
	RIFLE = { damage = 3, range = 250 },
	AIM = { crossThird = 0.4, crossFirst = 0.5 },
}

local function findPath(root, path)
	local inst = root
	for _, n in ipairs(path) do
		inst = inst and inst:WaitForChild(n, 2)
	end
	return inst
end
local function tryRequire(path)
	local ok, res = pcall(function()
		local m = findPath(RS, path)
		return m and require(m)
	end)
	return ok and res or nil
end

local Hunting = tryRequire({ "Shared", "Data", "Hunting" })
local HuntStore = tryRequire({ "Game", "Stores", "HuntStore" })
local ShotRules = tryRequire({ "Shared", "Modules", "ShotRules" })
local Service = tryRequire({ "Game", "Features", "Services", "Hunting", "HuntingServiceClient" })

local liveData = type(Hunting) == "table" and type(Hunting.SPECIES) == "table" and type(Hunting.WEAPONS) == "table"
	and type(Hunting.RIFLE) == "table" and type(Hunting.LOOT) == "table"
local D = liveData and Hunting or FALLBACK
local AIMDATA = (liveData and type(Hunting.AIM) == "table") and Hunting.AIM or FALLBACK.AIM

local speciesById, lootPrice = {}, {}
for _, s in ipairs(D.SPECIES) do speciesById[s.id] = s end
for _, l in ipairs(D.LOOT) do lootPrice[l.id] = l.price end

-- ===================== status (satu baris di kartu) =====================
local statusBox
local statusAt, statusText = 0, ""
local function setStatus(text, force)
	if not statusBox or text == statusText then return end
	local now = os.clock()
	if not force and now - statusAt < 0.25 then return end
	statusAt, statusText = now, text
	statusBox.Text = text
end

-- ===================== matematika murni =====================
local function lerp(a, b, t) return a + (b - a) * math.clamp(t, 0, 1) end

-- Solusi balistik busur rendah. Posisi proyektil = o + dir*speed*t - (0, g*t^2/2, 0) (bentuk sama dengan ShotRules.arc).
-- Hewan dianggap bergerak lurus: target + vel*(t + lead). Mengembalikan arahLuncur, waktuTerbang, titikCegat atau nil.
local function solveArc(o, target, vel, speed, g, lead)
	lead = lead or 0
	local t = (target - o).Magnitude / speed
	local p, theta, hx, hz
	for _ = 1, 8 do
		p = target + vel * (t + lead)
		local d = p - o
		hx, hz = d.X, d.Z
		local dist = math.sqrt(hx * hx + hz * hz)
		if dist < 1e-4 then return nil end
		if g <= 0 then
			t = d.Magnitude / speed
			theta = math.atan2(d.Y, dist)
		else
			local s2 = speed * speed
			local disc = s2 * s2 - g * (g * dist * dist + 2 * d.Y * s2)
			if disc < 0 then return nil end
			theta = math.atan((s2 - math.sqrt(disc)) / (g * dist))
			t = dist / (speed * math.cos(theta))
		end
	end
	local hm = math.sqrt(hx * hx + hz * hz)
	return Vector3.new(hx / hm * math.cos(theta), math.sin(theta), hz / hm * math.cos(theta)), t, p
end

-- arah bidik (yang harus diikuti sinar crosshair) <-> arah luncur (ShotRules.launch menambah derajat lift)
local function withLift(aim, liftDeg)
	local hm = math.sqrt(aim.X * aim.X + aim.Z * aim.Z)
	if hm < 1e-6 then return aim end
	local e = math.clamp(math.atan2(aim.Y, hm) + math.rad(liftDeg), -1.5707, 1.5707)
	return Vector3.new(aim.X / hm * math.cos(e), math.sin(e), aim.Z / hm * math.cos(e))
end
local function withoutLift(launch, liftDeg)
	return withLift(launch, -liftDeg)
end

-- ===================== senjata (otomatis dari tool yang dipegang) =====================
local function currentWeaponName()
	local ch = lp.Character
	local tool = ch and ch:FindFirstChildOfClass("Tool")
	if tool and (tool.Name == "HuntingSpear" or tool.Name == "Slingshot" or tool.Name == "ScopeRifle") then
		return tool.Name
	end
	return nil
end

local function weaponInfo(name)
	if name == "HuntingSpear" or name == "Slingshot" then
		local w = D.WEAPONS[name]
		return { kind = "arc", gravity = w.gravity, lift = w.lift, life = w.life, speed = w.speed, damage = w.damage, charge = w.charge or 0.7 }
	elseif name == "ScopeRifle" then
		return { kind = "ray", range = D.RIFLE.range, damage = D.RIFLE.damage }
	end
end

-- ===================== pelacakan hewan =====================
local tracks = {}
local conns = {}
local espFolder = Instance.new("Folder")
espFolder.Name = "HuntEsp"
espFolder.Parent = UI.gui

local function isTemplate(inst)
	local a = inst.Parent
	while a do
		if a.Name == "Animals" and a.Parent and a.Parent.Name == "Hunting" then return true end
		a = a.Parent
	end
	return false
end

local function speciesOf(inst)
	if speciesById[inst.Name] then return speciesById[inst.Name] end
	for _, k in ipairs({ "Species", "species", "Kind", "Id", "id" }) do
		local v = inst:GetAttribute(k)
		if type(v) == "string" and speciesById[v] then return speciesById[v] end
	end
end

local function fmtMoney(n)
	local s = tostring(math.floor(n))
	local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	return "Rp " .. (out:gsub("^,", ""))
end
local function priceOf(tr) return lootPrice[tr.spec.loot] or 0 end

local function makeEsp(tr)
	local hl = Instance.new("Highlight")
	hl.Adornee = tr.model
	hl.FillColor = tr.spec.color or Color3.new(1, 1, 1)
	hl.FillTransparency = 0.6
	hl.OutlineColor = tr.spec.legend and Color3.fromRGB(255, 215, 0) or Color3.new(1, 1, 1)
	hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	hl.Enabled = false
	hl.Parent = espFolder
	tr.hl = hl

	local part = tr.model.PrimaryPart or tr.model:FindFirstChildWhichIsA("BasePart", true)
	local bb = Instance.new("BillboardGui")
	bb.Adornee = part
	bb.AlwaysOnTop = true
	bb.Size = UDim2.fromOffset(190, 34)
	bb.StudsOffsetWorldSpace = Vector3.new(0, 3, 0)
	bb.Enabled = false
	bb.Parent = espFolder
	local lbl = Instance.new("TextLabel")
	lbl.BackgroundTransparency = 1
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.Font = Enum.Font.GothamBold
	lbl.TextSize = 13
	lbl.TextColor3 = tr.spec.legend and Color3.fromRGB(255, 215, 0) or Color3.new(1, 1, 1)
	lbl.TextStrokeTransparency = 0.3
	lbl.Parent = bb
	tr.bb, tr.lbl = bb, lbl
end

local function removeTrack(model)
	local tr = tracks[model]
	if not tr then return end
	tracks[model] = nil
	if tr.hl then tr.hl:Destroy() end
	if tr.bb then tr.bb:Destroy() end
end

local function addCandidate(inst)
	if tracks[inst] or not inst:IsA("Model") then return end
	local spec = speciesOf(inst)
	if not spec or isTemplate(inst) then return end
	if lp.Character and inst:IsDescendantOf(lp.Character) then return end
	if not inst:FindFirstChildWhichIsA("BasePart", true) then return end
	local tr = { model = inst, spec = spec, s = {}, vel = Vector3.zero, pos = inst:GetBoundingBox().Position }
	tracks[inst] = tr
	makeEsp(tr)
end

-- kecepatan dari sampel posisi selama `win` detik terakhir
local function velOver(s, now, win)
	local a = s[1]
	for i = 1, #s do
		if now - s[i][1] <= win then a = s[i] break end
	end
	local b = s[#s]
	local dt = b[1] - a[1]
	if dt < 0.04 then return nil end
	return (b[2] - a[2]) / dt
end

local function updateTrack(tr, now)
	local pos = tr.model:GetBoundingBox().Position
	tr.pos = pos
	table.insert(tr.s, { now, pos })
	while #tr.s > 2 and now - tr.s[1][1] > 0.5 do table.remove(tr.s, 1) end
	local vL = velOver(tr.s, now, 0.4)
	local vS = velOver(tr.s, now, 0.12)
	local v = vL or Vector3.zero
	if vL and vS then
		local ml, ms = vL.Magnitude, vS.Magnitude
		if ml > 0.5 and ms > 0.5 then
			-- arah baru saja berubah (> ~20 derajat): pakai jendela pendek agar lead ikut berbelok
			if vL:Dot(vS) / (ml * ms) < 0.94 then v = vS end
		elseif ms < 0.5 and ml > 0.5 then
			v = Vector3.zero -- baru berhenti
		end
	end
	v = Vector3.new(v.X, 0, v.Z) -- hewan mengikuti tanah; kecepatan vertikal tidak diekstrapolasi
	local sp = v.Magnitude
	if sp < 0.6 then
		v = Vector3.zero
	else
		local run = tr.spec.run or 20
		if sp > run * 1.6 + 3 then
			v = Vector3.zero -- sampel teleport / respawn
		else
			for _, c in ipairs({ tr.spec.walk, tr.spec.run }) do
				if c and math.abs(sp - c) < 0.2 * c then v = v.Unit * c break end
			end
		end
	end
	tr.vel = v
end

-- ===================== perkiraan titik awal lemparan =====================
local yawCF, smoothRel = CFrame.new(), nil
local originBias = nil -- selisih (ruang-kamera) yang diukur dari lemparan asli
local lastOrigin = nil

local function estimateOrigin(cf)
	local ch = lp.Character
	local hrp = ch and ch:FindFirstChild("HumanoidRootPart")
	local o = cf.Position
	if CFG.stabilize and hrp then
		local look = cf.LookVector
		local flat = Vector3.new(look.X, 0, look.Z)
		if flat.Magnitude > 1e-3 then yawCF = CFrame.lookAt(Vector3.zero, flat) end
		local rel = yawCF:PointToObjectSpace(cf.Position - hrp.Position)
		smoothRel = smoothRel and smoothRel:Lerp(rel, 0.08) or rel
		o = hrp.Position + yawCF:VectorToWorldSpace(smoothRel)
	end
	lastOrigin = o
	if CFG.useBias and originBias then
		o = o + cf:VectorToWorldSpace(originBias)
	end
	return o
end

local function handleOrigin()
	local ch = lp.Character
	local tool = ch and ch:FindFirstChildOfClass("Tool")
	local handle = tool and tool:FindFirstChild("Handle")
	if handle and handle:IsA("BasePart") then return handle.Position end
	if ch then return ch:GetPivot().Position + Vector3.new(0, 1.5, 0) end
end

-- ===================== crosshair =====================
-- Titik layar tempat game menembakkan sinar bidik (Throw.luau: ViewportPointToRay(X/2, Y*cross)); cross = crossFirst
-- di first person, crossThird selain itu. Mode first person dinilai dari JARAK ZOOM kamera ke fokusnya (bukan jarak
-- ke kepala yang ikut naik-turun saat melompat) dengan histeresis, supaya crosshair tidak bergeser saat karakter lompat.
local firstPerson = false
local function crosshairY()
	local cam = workspace.CurrentCamera
	if cam then
		if lp.CameraMode == Enum.CameraMode.LockFirstPerson then
			firstPerson = true
		else
			local zoom = (cam.CFrame.Position - cam.Focus.Position).Magnitude
			if firstPerson then
				if zoom > 1.6 then firstPerson = false end
			elseif zoom < 0.8 then
				firstPerson = true
			end
		end
	end
	return firstPerson and (AIMDATA.crossFirst or 0.5) or (AIMDATA.crossThird or 0.5)
end

local crossGui, cross, crossParts = nil, nil, {}
do
	local okC = pcall(function()
		crossGui = Instance.new("ScreenGui")
		crossGui.Name = "JestHuntCross"
		crossGui.ResetOnSpawn = false
		crossGui.IgnoreGuiInset = true
		crossGui.DisplayOrder = 998
		crossGui.Parent = UI.gui.Parent
		cross = UI.make("Frame", { Name = "Cross", Size = UDim2.fromOffset(30, 30), AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.4), BackgroundTransparency = 1, Visible = false }, crossGui)
		local function piece(size, pos)
			local f = UI.make("Frame", { Size = size, Position = pos, BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0 }, cross)
			UI.make("UIStroke", { Thickness = 1, Color = Color3.new(0, 0, 0) }, f)
			table.insert(crossParts, f)
		end
		piece(UDim2.fromOffset(3, 3), UDim2.fromOffset(13, 13))
		piece(UDim2.fromOffset(2, 7), UDim2.fromOffset(14, 2))
		piece(UDim2.fromOffset(2, 7), UDim2.fromOffset(14, 21))
		piece(UDim2.fromOffset(7, 2), UDim2.fromOffset(2, 14))
		piece(UDim2.fromOffset(7, 2), UDim2.fromOffset(21, 14))
	end)
	if not okC then
		cross = nil
		if crossGui then pcall(function() crossGui:Destroy() end) crossGui = nil end
	end
end

-- ===================== penanda hewan terkunci =====================
local lockedModel, lockSince, lockSeen = nil, 0, 0
local lockHl
local function showLock(model)
	if not lockHl or not lockHl.Parent then
		lockHl = Instance.new("Highlight")
		lockHl.FillColor = Color3.fromRGB(255, 50, 50)
		lockHl.OutlineColor = Color3.new(1, 1, 1)
		lockHl.FillTransparency = 0.35
		lockHl.OutlineTransparency = 0
		lockHl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
		lockHl.Parent = espFolder
	end
	lockHl.Adornee = model
	lockHl.Enabled = true
	lockSeen = os.clock()
end
local function hideLock()
	if lockHl then lockHl.Enabled = false end
end

-- ===================== pemilihan target =====================
-- cands: { tr, ang, price, aim, info } -- sudah di dalam kerucut dan terjangkau.
-- crosshair: terdekat ke crosshair; berpindah hanya bila hewan lain jelas lebih dekat.
-- price: hewan termahal di dalam kerucut (seri -> terdekat); berpindah hanya ke hewan yang LEBIH mahal.
-- Di kedua mode, target yang sedang terkunci dipertahankan minimal 0,35 detik.
local function choose(cands, now)
	local lockedC
	for _, c in ipairs(cands) do
		if c.tr.model == lockedModel then lockedC = c break end
	end
	local best
	if CFG.priority == "price" then
		for _, c in ipairs(cands) do
			if not best or c.price > best.price or (c.price == best.price and c.ang < best.ang) then best = c end
		end
		if lockedC and best and best.tr.model ~= lockedModel then
			if best.price <= lockedC.price or now - lockSince <= 0.35 then best = lockedC end
		end
	else
		for _, c in ipairs(cands) do
			if not best or c.ang < best.ang then best = c end
		end
		if lockedC and best and best.tr.model ~= lockedModel then
			if not (best.ang < lockedC.ang * 0.6 and now - lockSince > 0.35) then best = lockedC end
		end
	end
	return best
end

-- ===================== bidik =====================
-- Metode utama: baca garis busur bawaan game dengan membungkus ShotRules.arc (titik awal, kecepatan, gravitasi),
-- pelajari hubungan arah kamera -> arah luncur game, lalu putar kamera agar garis game itu melewati posisi hewan.
-- Cadangan (garis tidak terbaca): hitung lemparan dari data senjata dan bidik kamera langsung.
local captured = nil -- busur preview terakhir dari game: { o, v, g, t }
local capCtx = nil -- konteks filter, hanya terisi saat senjata busur sedang dibidik

local function computeAim(origin, tr, w, speed, g)
	if w.kind == "ray" then
		if (tr.pos - origin).Magnitude > w.range then return nil end
		local p = tr.pos + tr.vel * math.max(CFG.lead, 0)
		return (p - origin).Unit, p, nil
	end
	local launch, t, p = solveArc(origin, tr.pos, tr.vel, speed, g, CFG.lead)
	if not launch or t > w.life then return nil end
	return withoutLift(launch, w.lift), p, { launch = launch, T = t }
end

-- cadangan: kamera yang sinar crosshair-nya mengikuti arah d
local function cameraForAim(camPos, d)
	return CFrame.new(camPos) * CFrame.lookAt(Vector3.zero, d).Rotation
end

-- Kamera yang membuat arah luncur game sama dengan `launch`, diberi arah luncur game dalam ruang-kamera `lloc`
-- (bebas roll: pengurangan yaw/pitch, tepat bila lloc tidak punya komponen menyamping).
local function cameraForLaunch(camPos, launch, lloc)
	local pT = math.asin(math.clamp(launch.Y, -1, 1))
	local yT = math.atan2(-launch.X, -launch.Z)
	local pL = math.asin(math.clamp(lloc.Y, -1, 1))
	local yL = math.atan2(-lloc.X, -lloc.Z)
	local pitch = math.clamp(pT - pL, -1.45, 1.45)
	return CFrame.new(camPos) * CFrame.Angles(0, yT - yL, 0) * CFrame.Angles(pitch, 0, 0)
end

local wasOpen, sessionStart, sessionNoted = false, 0, false
local calib = { vec = nil, n = 0, stable = 0, lastT = 0 }
local overrodeAt = 0
local lastLock
local function resetCalib() calib.vec, calib.n, calib.stable, calib.lastT = nil, 0, 0, 0 end

local function aimGateOpen()
	if not CFG.onlyWhileAiming then return true end
	if HuntStore then
		local ok1, aiming = pcall(function() return HuntStore.aiming() end)
		local ok2, scope = pcall(function() return HuntStore.scope() end)
		if ok1 or ok2 then return (ok1 and aiming == true) or (ok2 and scope ~= nil) end
	end
	return #UIS:GetMouseButtonsPressed() > 0
end

-- pilih target SEBELUM membidik: hewan terpilih diberi garis merah, dan tetap jadi kunci saat mulai membidik
local function preselect(nm)
	local w = D.WEAPONS[nm]
	if type(w) ~= "table" or type(w.speed) ~= "table" or type(w.gravity) ~= "number" then return end
	local origin = handleOrigin()
	if not origin then return end
	local vp = camera.ViewportSize
	local ray = camera:ViewportPointToRay(vp.X / 2, vp.Y * crosshairY())
	local look = ray.Direction.Unit
	local camPos = camera.CFrame.Position
	local now = os.clock()
	local half = math.rad(AIM_FOV / 2)
	local speed = w.speed[2]
	local cands = {}
	for model, tr in pairs(tracks) do
		local to = tr.pos - camPos
		if to.Magnitude > 1 then
			local ang = math.acos(math.clamp(look:Dot(to.Unit), -1, 1))
			local limit = (model == lockedModel) and half * 1.5 or half
			if ang <= limit then
				local launch, t = solveArc(origin, tr.pos, tr.vel, speed, w.gravity, CFG.lead)
				if launch and t <= (w.life or 2) then
					cands[#cands + 1] = { tr = tr, ang = ang, price = priceOf(tr) }
				end
			end
		end
	end
	local pick = choose(cands, now)
	if pick then
		if pick.tr.model ~= lockedModel then lockedModel, lockSince = pick.tr.model, now end
		showLock(pick.tr.model)
		setStatus(("Target: %s (%s) | %dm"):format(pick.tr.spec.name, fmtMoney(pick.price), (pick.tr.pos - origin).Magnitude))
	else
		lockedModel = nil
		setStatus("Tidak ada hewan di dalam kerucut bidik")
	end
end

local previewErr = false
local function aimStep()
	local now = os.clock()
	camera = workspace.CurrentCamera or camera
	local cf = camera.CFrame
	local nm = currentWeaponName()
	local arcWeapon = nm == "HuntingSpear" or nm == "Slingshot"
	local open = CFG.aimOn and aimGateOpen()
	local w = (open and nm) and weaponInfo(nm) or nil
	if not (open and w) then
		wasOpen = false
		capCtx, captured, lastLock = nil, nil, nil
		resetCalib()
		estimateOrigin(cf) -- menjaga filter titik awal tetap hangat
		if CFG.aimOn and arcWeapon and not open then
			local okP = pcall(preselect, nm)
			if not okP and not previewErr then
				previewErr = true
				setStatus("Pratinjau target gagal", true)
			end
		else
			lockedModel = nil
		end
		if os.clock() - lockSeen > 0.25 then hideLock() end
		return
	end
	if not wasOpen then
		sessionStart, sessionNoted, overrodeAt = now, false, 0
		resetCalib()
	end
	wasOpen = true

	if w.kind == "arc" then
		capCtx = { s1 = w.speed[1], s2 = w.speed[2], g = w.gravity, cam = cf.Position }
	else
		capCtx = nil
	end
	local capAge = (captured and w.kind == "arc") and (now - captured.t) or math.huge
	local cap = capAge < 0.6 and captured or nil
	if w.kind == "arc" and not sessionNoted and now - sessionStart > 0.6 then
		sessionNoted = true
		if not cap then setStatus("Garis busur game tidak terbaca: bidik memakai data senjata", true) end
	end

	-- pelajari hubungan arah luncur game dengan kamera, hanya dari frame yang tidak kita ubah
	if cap and capAge < 0.15 and cap.t ~= calib.lastT and now - overrodeAt > 0.05 then
		calib.lastT = cap.t
		local v = cf:VectorToObjectSpace(cap.v.Unit)
		if calib.vec then
			local ang = math.deg(math.acos(math.clamp(calib.vec:Dot(v), -1, 1)))
			calib.stable = ang < 0.5 and calib.stable + 1 or 0
			calib.vec = calib.vec:Lerp(v, 0.4).Unit
		else
			calib.vec = v
		end
		calib.n += 1
	end
	local calibReady = calib.vec ~= nil and (calib.stable >= 3 or (calib.n >= 2 and now - sessionStart > 1.2))

	local modelOrigin = estimateOrigin(cf)
	local origin = cap and cap.o or modelOrigin
	local speed, g
	if w.kind == "arc" then
		if cap then
			speed, g = cap.v.Magnitude, cap.g
		else
			speed, g = lerp(w.speed[1], w.speed[2], CFG.aimPower), w.gravity
		end
	end

	-- kandidat di dalam kerucut bidik (hewan yang sedang terkunci boleh sedikit lebih lebar)
	local half = math.rad(AIM_FOV / 2)
	local cands = {}
	for model, tr in pairs(tracks) do
		local to = tr.pos - origin
		if to.Magnitude > 1 then
			local ang = math.acos(math.clamp(cf.LookVector:Dot(to.Unit), -1, 1))
			local limit = (model == lockedModel) and half * 1.5 or half
			if ang <= limit then
				local aim, _, info = computeAim(origin, tr, w, speed, g)
				if aim then
					cands[#cands + 1] = { tr = tr, ang = ang, price = priceOf(tr), aim = aim, info = info }
				end
			end
		end
	end
	local pick = choose(cands, now)
	if not pick then
		lockedModel, lastLock = nil, nil
		setStatus("Tidak ada hewan di dalam kerucut bidik")
		return
	end
	if pick.tr.model ~= lockedModel then lockedModel, lockSince = pick.tr.model, now end
	showLock(pick.tr.model)
	local best, bestAim, bestInfo = pick.tr, pick.aim, pick.info

	local final
	if cap and bestInfo then
		if not calibReady then return end -- masih belajar hubungan kamera -> luncur: kamera dibiarkan
		if lastLock and now - overrodeAt < 0.1 then
			local err = math.deg(math.acos(math.clamp(cap.v.Unit:Dot(lastLock.launch), -1, 1)))
			setStatus(("KUNCI: %s (%s) | v=%.0f | selisih busur %.1f°"):format(best.spec.name, fmtMoney(pick.price), speed, err))
		end
		final = cameraForLaunch(cf.Position, bestInfo.launch, calib.vec)
	else
		setStatus(("KUNCI: %s (%s)"):format(best.spec.name, fmtMoney(pick.price)))
		final = cameraForAim(cf.Position, bestAim)
	end
	lastLock = { t = now, launch = bestInfo and bestInfo.launch or bestAim }
	overrodeAt = now
	camera.CFrame = (CFG.aimAlpha >= 0.999) and final or cf:Lerp(final, CFG.aimAlpha)
end

-- ===================== pengait ke game =====================
local function trySet(t, k, v)
	if pcall(function() t[k] = v end) then return true end
	if setreadonly then
		pcall(setreadonly, t, false)
		return pcall(function() t[k] = v end)
	end
	return false
end

-- baca busur preview game
local origArc
if type(ShotRules) == "table" and type(ShotRules.arc) == "function" then
	local orig = ShotRules.arc
	local ok = trySet(ShotRules, "arc", function(o, v, g, t)
		local c = capCtx
		if c and typeof(o) == "Vector3" and typeof(v) == "Vector3" and type(g) == "number" then
			local m = v.Magnitude
			if m >= c.s1 * 0.8 and m <= c.s2 * 1.25 and math.abs(g - c.g) < 1 and (o - c.cam).Magnitude < 30 then
				captured = { o = o, v = v, g = g, t = os.clock() }
			end
		end
		return orig(o, v, g, t)
	end)
	if ok then origArc = orig end
end

-- ukur selisih titik awal lemparan asli (Service.throw / fire) dibanding perkiraan kita
local hooked = {}
local function onThrow(...)
	local n = select("#", ...)
	local args = { ... }
	local cf = camera.CFrame
	for i = 1, n do
		local a = args[i]
		if typeof(a) == "Vector3" and (a - cf.Position).Magnitude < 25 and math.abs(a.Magnitude - 1) > 0.02 then
			if lastOrigin then
				local b = cf:VectorToObjectSpace(a - lastOrigin)
				if b.Magnitude < 12 then originBias = originBias and originBias:Lerp(b, 0.5) or b end
			end
			break
		end
	end
end
if type(Service) == "table" then
	for _, key in ipairs({ "throw", "fire" }) do
		local orig = rawget(Service, key)
		if type(orig) == "function" then
			Service[key] = function(...)
				pcall(onThrow, ...)
				return orig(...)
			end
			hooked[#hooked + 1] = { key, orig }
		end
	end
end

-- hitbox besar bawaan: skala ukuran kotak hit per spesies di data game (sisi klien)
local sizeOrig = {}
if liveData and HITBOX_SCALE ~= 1 then
	for _, sp in ipairs(D.SPECIES) do
		local sz = sp.size
		if type(sz) == "table" and type(sz[1]) == "number" then
			sizeOrig[sp] = { sz[1], sz[2], sz[3] }
			for i = 1, 3 do trySet(sz, i, sizeOrig[sp][i] * HITBOX_SCALE) end
		end
	end
end

-- ===================== GUI (kartu di tab Hunting) =====================
local card = UI.card(page, "HUNTING")
UI.toggle(card, "ESP hewan", function() return CFG.espOn end, function() CFG.espOn = not CFG.espOn end)
UI.toggle(card, "Aim assist", function() return CFG.aimOn end, function()
	CFG.aimOn = not CFG.aimOn
	lockedModel = nil
end)
local PRIORITY_TEXT = {
	crosshair = "🎯 Prioritas bidik: Crosshair",
	price = "💰 Prioritas bidik: Hewan termahal",
}
local prioBtn
prioBtn = UI.button(card, PRIORITY_TEXT[CFG.priority], "soft", function()
	CFG.priority = (CFG.priority == "crosshair") and "price" or "crosshair"
	prioBtn.Text = PRIORITY_TEXT[CFG.priority]
	lockedModel = nil
end)
statusBox = UI.status(card, 44)
statusBox.Text = "Siap. Nyalakan ESP dan Aim assist."

-- ===================== loop utama =====================
for _, d in ipairs(workspace:GetDescendants()) do addCandidate(d) end
conns[#conns + 1] = workspace.DescendantAdded:Connect(function(d) task.defer(addCandidate, d) end)

-- pembaruan jejak berjalan tepat sebelum langkah bidik agar keduanya melihat posisi hewan frame yang sama
RunService:BindToRenderStep("JestHuntTrack", Enum.RenderPriority.Last.Value - 1, function()
	local now = os.clock()
	for model, tr in pairs(tracks) do
		if not model:IsDescendantOf(workspace) then removeTrack(model) else updateTrack(tr, now) end
	end
end)
local aimErrShown = false
RunService:BindToRenderStep("JestHuntAim", Enum.RenderPriority.Last.Value, function()
	local ok, err = pcall(aimStep)
	if not ok and not aimErrShown then
		aimErrShown = true
		setStatus("Error bidik: " .. tostring(err), true)
	end
end)

local espAcc = 0
conns[#conns + 1] = RunService.Heartbeat:Connect(function(dt)
	espAcc += dt
	if espAcc < 0.1 then return end
	espAcc = 0
	local nm = currentWeaponName()
	local w = nm and weaponInfo(nm)
	local dmg = (w and w.damage) or 1
	local camPos = camera.CFrame.Position
	for _, tr in pairs(tracks) do
		local dist = (tr.pos - camPos).Magnitude
		local on = CFG.espOn and dist <= CFG.espMaxDist
		if tr.hl then tr.hl.Enabled = on end
		if tr.bb then tr.bb.Enabled = on end
		if on then
			local parts = { tr.spec.name, ("%dm"):format(dist) }
			local price = lootPrice[tr.spec.loot]
			if price then parts[#parts + 1] = fmtMoney(price) end
			parts[#parts + 1] = ("%d hit"):format(math.ceil((tr.spec.hp or 1) / dmg))
			parts[#parts + 1] = ("%.0f st/s"):format(tr.vel.Magnitude)
			if tr.spec.legend then parts[1] = "★ " .. parts[1] end
			tr.lbl.Text = table.concat(parts, " · ")
		end
	end
end)

-- crosshair: tampil selama memegang tombak/ketapel, membidik atau tidak; posisi dihaluskan
local crossYS
conns[#conns + 1] = RunService.RenderStepped:Connect(function(dt)
	if not cross then return end
	local nm = currentWeaponName()
	local show = nm == "HuntingSpear" or nm == "Slingshot"
	if show and HuntStore then
		local ok2, scope = pcall(function() return HuntStore.scope() end)
		if ok2 and scope ~= nil then show = false end
	end
	cross.Visible = show
	if show then
		local target = crosshairY()
		crossYS = crossYS and (crossYS + (target - crossYS) * math.min(1, dt * 14)) or target
		cross.Position = UDim2.fromScale(0.5, crossYS)
		local col = (os.clock() - lockSeen < 0.25) and Color3.fromRGB(255, 60, 60) or Color3.new(1, 1, 1)
		for _, f in ipairs(crossParts) do f.BackgroundColor3 = col end
	end
end)

-- ===== cleanup (satu jalur) =====
env.HuntCleanup = function()
	pcall(function() RunService:UnbindFromRenderStep("JestHuntAim") end)
	pcall(function() RunService:UnbindFromRenderStep("JestHuntTrack") end)
	for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
	if origArc and type(ShotRules) == "table" then trySet(ShotRules, "arc", origArc) end
	if type(Service) == "table" then
		for _, h in ipairs(hooked) do Service[h[1]] = h[2] end
	end
	for sp, o in pairs(sizeOrig) do
		for i = 1, 3 do trySet(sp.size, i, o[i]) end
	end
	for m in pairs(tracks) do removeTrack(m) end
	pcall(function() espFolder:Destroy() end)
	if crossGui then pcall(function() crossGui:Destroy() end) end
	env.HuntCleanup = nil
end
return true
end

-- ===================================================================
-- TAG JESTHUB: logo melayang di atas kepala sesama pengguna script.
-- Klien Roblox tidak bisa saling melihat script, jadi tiap pengguna melapor
-- ke Firebase Realtime Database (PRESENCE_URL). Role orang lain TIDAK dibaca
-- dari database, melainkan dari whitelist, sehingga tidak bisa dipalsukan.
-- ===================================================================
local function startTag(UI, page)
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local HttpService = game:GetService("HttpService")
local lp = Players.LocalPlayer
local env = (getgenv and getgenv()) or _G
if env.JestTagCleanup then pcall(env.JestTagCleanup) end

local READ_SECS = 1 -- jeda baca daftar: pengguna baru terdeteksi dalam kira-kira 1-2 detik
local SEND_SECS = 2 -- jeda lapor posisi
local HANG_SECS = 8 -- permintaan yang lebih lama dari ini tidak lagi ditunggu
local EXPIRE_SECS = 15 -- laporan lebih tua dari ini dianggap sudah keluar
local STYLE = {
	Free = { text = "FREE", size = 36, ring = Color3.fromRGB(140, 145, 160), thick = 2, back = Color3.fromRGB(225, 227, 232) },
	Basic = { text = "BASIC", size = 40, ring = Color3.fromRGB(190, 190, 190), thick = 2, back = Color3.fromRGB(245, 245, 245) },
	Premium = { text = "⭐ PREMIUM", size = 48, ring = Color3.fromRGB(255, 202, 24), thick = 4, back = Color3.fromRGB(255, 243, 196) },
	Owner = { text = "👑 OWNER", size = 58, ring = Color3.fromRGB(235, 40, 90), thick = 5, back = Color3.fromRGB(60, 20, 70) },
}

local send = (syn and syn.request) or (http and http.request) or request or http_request
	or (fluxus and fluxus.request) or (krnl and krnl.request)
local base = (string.gsub(PRESENCE_URL, "/+$", ""))
if base == "" or not send then return true end -- URL kosong atau executor tanpa request()

local alive = true
local present = {} -- [userId] = { pos = Vector3 }
local tags = {} -- [userId] = { gui, label, anchor, tier }
local room = base .. "/jesthub/" .. (game.JobId ~= "" and game.JobId or "studio")
local mine = room .. "/" .. lp.UserId .. ".json"

local holderGui = lp:WaitForChild("PlayerGui") -- BillboardGui hanya bisa diklik andal dari PlayerGui
local folder = Instance.new("Folder")
folder.Name = "JestTagAnchors"
folder.Parent = Workspace

local function finite(n) -- koordinat
	return type(n) == "number" and n == n and math.abs(n) < 1e6
end
local function validTime(n) -- detik epoch Unix (sekitar 1,8 miliar), jadi batasnya beda dari koordinat
	return type(n) == "number" and n > 0 and n < 1e11
end
local function rootOf(player)
	local ch = player.Character
	local root = ch and ch:FindFirstChild("HumanoidRootPart")
	if root and root:IsDescendantOf(Workspace) then return root end
	return nil
end
local function call(method, url, body)
	local ok, res = pcall(send, {
		Url = url, Method = method, Body = body, Headers = { ["Content-Type"] = "application/json" },
	})
	if not ok then return nil, tostring(res) end
	if not res or (res.StatusCode and res.StatusCode >= 300) then
		return nil, "status " .. tostring(res and res.StatusCode)
	end
	return res.Body or ""
end

-- Hide Tag (semua role), disimpan sehingga bertahan setelah script dijalankan ulang.
-- Owner: posisi tidak dikirim sama sekali, jadi tersembunyi dari semua orang.
-- Selain Owner: posisi tetap dikirim dengan tanda h, supaya Owner masih bisa melihat.
local hideFile = "jesthub_sembunyi_" .. lp.UserId .. ".txt"
local hidden = false
pcall(function() hidden = isfile(hideFile) and readfile(hideFile) == "1" end)
if hidden and Role.tier == "Owner" then task.spawn(call, "DELETE", mine) end

-- Semua role: tidak menggambar logo orang lain di layar sendiri. Posisi sendiri tetap dikirim.
local hideOthersFile = "jesthub_sembunyi_lain_" .. lp.UserId .. ".txt"
local hideOthers = false
pcall(function() hideOthers = isfile(hideOthersFile) and readfile(hideOthersFile) == "1" end)

local function teleportTo(userId)
	local target = Players:GetPlayerByUserId(userId)
	local me = rootOf(lp)
	local info = present[userId]
	if not target or not me or not info then return end
	local theirs = rootOf(target)
	local goal
	if theirs then
		goal = theirs.CFrame * CFrame.new(0, 0, 3) -- tepat di belakangnya
	else
		goal = CFrame.new(info.pos + Vector3.new(0, 3, 0)) -- karakternya belum dimuat klien: pakai posisi laporan
		pcall(function() lp:RequestStreamAroundAsync(info.pos) end)
	end
	local ch = lp.Character
	local hum = ch and ch:FindFirstChildOfClass("Humanoid")
	if hum and hum.SeatPart then
		hum.Sit = false
		task.wait(0.1)
	end
	me.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
	ch:PivotTo(goal)
end

-- hiasan khusus Owner: aura, cincin berlawanan arah, bintang mengorbit, mahkota, dan teks berkilau.
-- Bagian di luar lingkaran logo adalah saudara tombol (bukan anaknya) agar aura bisa berada di belakang logo,
-- jadi masing-masing diberi gerak melayang yang sama dengan tombol.
local GOLD, PINK, VIOLET = Color3.fromRGB(255, 214, 84), Color3.fromRGB(255, 58, 118), Color3.fromRGB(152, 86, 255)
local function floating(inst, y)
	inst.Position = UDim2.new(0.5, 0, 0, y)
	UI.fx.tween(inst, 1.1, { Position = UDim2.new(0.5, 0, 0, y + 10) }, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)
end
local function circle(parent, y, size, zindex)
	local f = make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(size, size), BackgroundTransparency = 1,
		BorderSizePixel = 0, ZIndex = zindex,
	}, parent)
	corner(f, size)
	floating(f, y)
	return f
end
-- kilau bintang empat sudut dari dua batang yang meruncing: digambar, karena glyph bintang tampil kotak di Roblox
local function sparkle(parent, at, size, color)
	local star = make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(at[1], at[2]), Size = UDim2.fromOffset(size, size),
		BackgroundTransparency = 1, BorderSizePixel = 0,
	}, parent)
	local fade = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0), NumberSequenceKeypoint.new(1, 1),
	})
	for _, bar in ipairs({ { 3, size, 90 }, { size, 3, 0 } }) do
		local ray = make("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(bar[1], bar[2]),
			BackgroundColor3 = color, BorderSizePixel = 0,
		}, star)
		make("UIGradient", { Transparency = fade, Rotation = bar[3] }, ray)
	end
	local core = make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(size // 3, size // 3),
		BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0,
	}, star)
	corner(core, size)
	return make("UIScale", { Scale = 1 }, star)
end
local function ownerEffects(bb, btn, ringLine, text, size, top)
	local center = top + size // 2

	local aura = circle(bb, center, size + 22, 1)
	aura.BackgroundColor3, aura.BackgroundTransparency = VIOLET, 0.55
	UI.fx.pop(aura, 0.2, 0.7)
	UI.fx.tween(aura, 0.9, { Size = UDim2.fromOffset(size + 36, size + 36), BackgroundTransparency = 0.88,
		BackgroundColor3 = PINK }, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)

	-- cincin logo: emas, merah muda, ungu yang berputar
	ringLine.Color = Color3.new(1, 1, 1)
	local colors = make("UIGradient", { Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, GOLD), ColorSequenceKeypoint.new(0.33, PINK),
		ColorSequenceKeypoint.new(0.66, VIOLET), ColorSequenceKeypoint.new(1, GOLD),
	}) }, ringLine)
	UI.fx.tween(colors, 1.4, { Rotation = 360 }, Enum.EasingStyle.Linear, nil, -1)

	-- cincin luar berupa dua busur komet yang berputar ke arah sebaliknya
	local comet = stroke(circle(bb, center, size + 18, 3), Color3.new(1, 1, 1), 2)
	local arc = make("UIGradient", {
		Color = ColorSequence.new(GOLD, PINK),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.45, 1),
			NumberSequenceKeypoint.new(0.55, 1), NumberSequenceKeypoint.new(1, 0),
		}),
	}, comet)
	UI.fx.tween(arc, 1.9, { Rotation = -360 }, Enum.EasingStyle.Linear, nil, -1)

	-- empat bintang mengorbit sambil berkelip
	local orbit = circle(bb, center, size + 34, 4)
	for i, at in ipairs({ { 0.5, 0 }, { 1, 0.5 }, { 0.5, 1 }, { 0, 0.5 } }) do
		local big = i % 2 == 1
		local twinkle = sparkle(orbit, at, big and 24 or 16, big and GOLD or Color3.new(1, 1, 1))
		UI.fx.tween(twinkle, 0.35 + i * 0.12, { Scale = 0.35 }, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)
	end
	UI.fx.tween(orbit, 3.2, { Rotation = 360 }, Enum.EasingStyle.Linear, nil, -1)

	local crown = make("TextLabel", {
		AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(34, 28), BackgroundTransparency = 1,
		Text = "👑", TextSize = 25, Rotation = -14, ZIndex = 5,
	}, bb)
	floating(crown, top - 15)
	UI.fx.tween(crown, 0.8, { Rotation = 14 }, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)
	UI.fx.pop(crown, 0.1, 0.8)

	text.TextColor3 = Color3.new(1, 1, 1)
	UI.fx.shimmer(text, GOLD, PINK, 1.5)

	task.spawn(function() -- denyut kedua, bergantian dengan denyut pertama
		task.wait(0.6)
		if btn.Parent then UI.fx.halo(btn, VIOLET, size // 2, 1.2, 1.4) end
	end)
end

local lastTeleport = 0
local function makeTag(userId, tier)
	local st = STYLE[tier]
	local top = tier == "Owner" and 34 or 14 -- Owner butuh ruang untuk mahkota
	local drop = tier == "Owner" and 12 or 0 -- jarak teks agar bintang tidak menabraknya
	local bb = make("BillboardGui", {
		Name = "JestTag", Size = UDim2.fromOffset(150, st.size + top + drop + 40), ZIndexBehavior = Enum.ZIndexBehavior.Sibling, AlwaysOnTop = true, Active = true,
		LightInfluence = 0, MaxDistance = math.huge, ResetOnSpawn = false,
		StudsOffsetWorldSpace = Vector3.new(0, 5, 0),
	}, nil)
	local btn = make("TextButton", {
		AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, top), Size = UDim2.fromOffset(st.size, st.size), ZIndex = 2,
		BackgroundColor3 = st.back, Text = "JH", TextSize = 14, Font = Enum.Font.GothamBlack, TextColor3 = st.ring,
		BorderSizePixel = 0, Active = true,
	}, bb)
	corner(btn, st.size // 2)
	local ringLine = stroke(btn, st.ring, st.thick)
	if tier ~= "Owner" then UI.fx.spinStroke(ringLine, st.ring, Color3.new(1, 1, 1), 2.6) end
	if tier == "Premium" or tier == "Owner" then UI.fx.halo(btn, st.ring, st.size // 2, tier == "Owner" and 1.2 or 1.7, 1.4) end
	UI.fx.tween(btn, 1.1, { Position = UDim2.new(0.5, 0, 0, top + 10) }, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true) -- melayang naik turun
	UI.fx.pop(btn, 0.1, 0.5)
	local img = make("ImageLabel", {
		Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Image = "", ScaleType = Enum.ScaleType.Fit,
	}, btn)
	corner(img, st.size // 2)
	loadRemoteImage(img, LOGO_URL)
	local text = make("TextLabel", {
		Position = UDim2.fromOffset(0, st.size + top + drop + 13), Size = UDim2.new(1, 0, 0, 27), BackgroundTransparency = 1,
		Font = Enum.Font.GothamBold, TextSize = 11, TextColor3 = st.ring, TextStrokeTransparency = 0,
		TextStrokeColor3 = Color3.new(0, 0, 0), Text = st.text,
	}, bb)
	if tier == "Owner" then ownerEffects(bb, btn, ringLine, text, st.size, top) end
	btn.Activated:Connect(function()
		if Role.tier == "Free" then return end -- teleport lewat Tag bukan fitur Free
		if os.clock() - lastTeleport < 1 then return end
		lastTeleport = os.clock()
		pcall(teleportTo, userId)
	end)
	bb.Parent = holderGui
	return { gui = bb, label = text, tier = tier }
end

local function dropTag(userId)
	local t = tags[userId]
	if not t then return end
	t.gui:Destroy()
	if t.anchor then t.anchor:Destroy() end
	tags[userId] = nil
end

local function canSee(userId)
	local info = present[userId]
	local player = Players:GetPlayerByUserId(userId)
	if not info or not player then return false end
	local tier = Role.tierOf(player.Name)
	if tier == "Blacklist" then return false end
	-- Owner menembus Hide Tag role di bawahnya, tetapi tidak milik sesama Owner
	if info.hidden and (Role.tier ~= "Owner" or tier == "Owner") then return false end
	-- Hide Other's Tag milik role bawah tidak berlaku terhadap Owner
	if hideOthers then return Role.tier ~= "Owner" and tier == "Owner" end
	return true
end

local function draw()
	local me = rootOf(lp)
	for userId in pairs(tags) do
		if not canSee(userId) then dropTag(userId) end
	end
	for userId, info in pairs(present) do
		local player = Players:GetPlayerByUserId(userId)
		if player and canSee(userId) then
			local tier = Role.tierOf(player.Name)
			if tier then
				local t = tags[userId]
				if t and (t.tier ~= tier or not t.gui.Parent) then dropTag(userId); t = nil end
				if not t then
					t = makeTag(userId, tier)
					tags[userId] = t
				end
				local root = rootOf(player)
				local at = root
				if not root then
					-- karakter di luar jangkauan streaming: tempelkan logo di posisi yang dilaporkan
					if not t.anchor then
						t.anchor = make("Part", {
							Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false,
							Transparency = 1, Size = Vector3.new(0.2, 0.2, 0.2),
						}, folder)
					end
					t.anchor.Position = info.pos
					at = t.anchor
				end
				if t.gui.Adornee ~= at then t.gui.Adornee = at end
				local label = STYLE[tier].text .. "\n" .. player.DisplayName
				if me then label ..= (" · %d st"):format(math.floor((at.Position - me.Position).Magnitude)) end
				if t.label.Text ~= label then t.label.Text = label end
			end
		end
	end
end

local function report()
	local root = rootOf(lp)
	local flag = hidden
	if not root or (flag and Role.tier == "Owner") then return end
	local p = root.Position
	call("PUT", mine, HttpService:JSONEncode({ t = Workspace:GetServerTimeNow(), x = p.X, y = p.Y, z = p.Z, h = flag or nil }))
	if hidden ~= flag then -- sakelar berubah saat laporan ini masih terkirim
		if Role.tier ~= "Owner" then report()
		elseif hidden then call("DELETE", mine) end
	end
end

local newest = 0 -- nomor permintaan baca terakhir yang hasilnya dipakai
local checkedFree = {} -- [userId] = kapan whitelist terakhir diperiksa ulang untuknya
local function sync(number)
	local body = call("GET", room .. ".json")
	if not body then return end
	local data = HttpService:JSONDecode(body)
	if not alive or number < newest then return end -- balasan lama yang datang terlambat
	newest = number
	local now = Workspace:GetServerTimeNow()
	local found, unknown = {}, false
	if type(data) == "table" then
		for key, v in pairs(data) do
			local userId = tonumber(key)
			local player = userId and userId ~= lp.UserId and Players:GetPlayerByUserId(userId)
			if player and type(v) == "table" and validTime(v.t) and finite(v.x) and finite(v.y) and finite(v.z)
				and math.abs(now - v.t) <= EXPIRE_SECS then
				found[userId] = { pos = Vector3.new(v.x, v.y, v.z), hidden = v.h == true }
				if Role.tierOf(player.Name) == "Free" and os.clock() - (checkedFree[userId] or -1e9) >= 60 then
					checkedFree[userId], unknown = os.clock(), true
				end
			end
		end
	end
	present = found
	if unknown then task.spawn(Role.refresh) end -- pelanggan yang baru ditambahkan ke whitelist
end

-- kirim dan baca berjalan sendiri-sendiri; satu permintaan lambat tidak menahan yang lain
local function every(secs, work)
	task.spawn(function()
		local busySince, number = nil, 0
		while alive do
			if not busySince or os.clock() - busySince >= HANG_SECS then
				busySince, number = os.clock(), number + 1
				local current = number
				task.spawn(function()
					work(current)
					if current == number then busySince = nil end
				end)
			end
			task.wait(secs)
		end
	end)
end
every(SEND_SECS, function() pcall(report) end)
every(READ_SECS, function(number) pcall(sync, number) end)
local characterConn = lp.CharacterAdded:Connect(function(ch)
	if alive and ch:WaitForChild("HumanoidRootPart", 10) then pcall(report) end
end)
task.spawn(function()
	while alive do
		pcall(draw)
		task.wait(0.2)
	end
end)

local tagCard = UI.card(page, "TAMPILAN TAG")
UI.toggle(tagCard, "Hide Tag", function() return hidden end, function()
	hidden = not hidden
	pcall(function() writefile(hideFile, hidden and "1" or "0") end)
	if hidden and Role.tier == "Owner" then task.spawn(call, "DELETE", mine) else task.spawn(report) end
end)
UI.toggle(tagCard, "Hide Other's Tag", function() return hideOthers end, function()
	hideOthers = not hideOthers
	pcall(function() writefile(hideOthersFile, hideOthers and "1" or "0") end)
	pcall(draw)
end)

env.JestTagCleanup = function()
	if not alive then return end
	alive = false
	characterConn:Disconnect()
	task.spawn(function()
		task.wait(1) -- beri waktu laporan yang sedang terkirim, agar tidak menghidupkan data lagi
		call("DELETE", mine)
	end)
	for userId in pairs(tags) do dropTag(userId) end
	pcall(function() folder:Destroy() end)
	env.JestTagCleanup = nil
end
return true
end

-- ===================================================================
-- MISC > GRAPHIC: LOW GRAPHIC
-- Semua perubahan disimpan nilai aslinya dan dipulihkan penuh saat dimatikan
-- atau saat hub ditutup. Efek hiasan buatan hub sendiri (folder MazeNav dan
-- JestTagAnchors di Workspace) dilewati supaya jalur labirin dan tag tidak rusak.
-- ===================================================================
local function startGraphics(UI, page)
local Lighting = game:GetService("Lighting")
local Workspace = game:GetService("Workspace")
local RunService = game:GetService("RunService")
local env = (getgenv and getgenv()) or _G
if env.JestGfxCleanup then pcall(env.JestGfxCleanup) end

local CHUNK = 400 -- objek diproses per bingkai saat memindai dunia
local QUEUE_PER_FRAME = 150 -- objek baru (streaming) diproses per bingkai
-- properti tersembunyi: hanya bisa lewat gethiddenproperty/sethiddenproperty milik executor
local HIDDEN = { Technology = true, Decoration = true }
local SWITCH_OFF = {
	Trail = true, Beam = true, Fire = true, Smoke = true, Sparkles = true,
	PointLight = true, SpotLight = true, SurfaceLight = true,
}
local POST = {
	BloomEffect = true, BlurEffect = true, ColorCorrectionEffect = true,
	DepthOfFieldEffect = true, SunRaysEffect = true,
}
local HUB_ROOTS = { "MazeNav", "JestTagAnchors" }

local alive, active = true, false
local gen, scanId = 0, 0 -- naik setiap ON/OFF atau pindai ulang; pekerja lama berhenti sendiri
local saved = setmetatable({}, { __mode = "k" }) -- [instans] = { [properti] = nilai asli }
local guards = {} -- [instans] = { [properti] = { value, conn } }: properti yang dijaga agar tidak dikembalikan permainan
local detached = {} -- SurfaceAppearance yang dilepas sementara
local detachedParent = setmetatable({}, { __mode = "v" }) -- induk asli, lemah supaya part yang sudah hancur tidak tertahan
local addedConns = {}
local queue, qHead, qTail = {}, 1, 0
local hide3d = false
local origQuality

-- ===== akses properti yang aman =====
local function getP(inst, prop) return inst[prop] end
local function setP(inst, prop, value) inst[prop] = value end
local function readProp(inst, prop)
	if HIDDEN[prop] and gethiddenproperty then
		local ok, value = pcall(gethiddenproperty, inst, prop)
		return ok, value
	end
	return pcall(getP, inst, prop)
end
local function writeProp(inst, prop, value)
	if HIDDEN[prop] and sethiddenproperty then
		return (pcall(sethiddenproperty, inst, prop, value))
	end
	return (pcall(setP, inst, prop, value))
end
-- always = true: nilai asli dicatat walau sama (dipakai properti yang dijaga)
local function setProp(inst, prop, value, always)
	local okRead, cur = readProp(inst, prop)
	if not okRead then return false end
	if cur == value and not always then return true end
	if not writeProp(inst, prop, value) then return false end
	local rec = saved[inst]
	if not rec then rec = {}; saved[inst] = rec end
	if rec[prop] == nil then rec[prop] = cur end
	return true
end
local function restoreProp(inst, prop)
	local rec = saved[inst]
	if rec and rec[prop] ~= nil then
		writeProp(inst, prop, rec[prop])
		rec[prop] = nil
	end
end
local function restoreInst(inst)
	local rec = saved[inst]
	if not rec then return end
	saved[inst] = nil
	for prop, value in pairs(rec) do writeProp(inst, prop, value) end
end

-- ===== properti yang dijaga: kalau permainan mengubahnya lagi, dipaksa balik =====
local function guard(inst, prop, value)
	if not setProp(inst, prop, value, true) then return end
	if HIDDEN[prop] then return end
	local okRead, readback = readProp(inst, prop)
	if okRead then value = readback end -- nilai float32 hasil baca, supaya pembanding tidak salah
	local g = guards[inst]
	if not g then g = {}; guards[inst] = g end
	local entry = g[prop]
	if entry then entry.value = value; return end
	entry = { value = value }
	g[prop] = entry
	local okc, conn = pcall(function()
		return inst:GetPropertyChangedSignal(prop):Connect(function()
			if not (active and alive) then return end
			local ok, cur = readProp(inst, prop)
			if ok and cur ~= entry.value then
				local rec = saved[inst]
				if rec then rec[prop] = cur end -- permainan memilih nilai baru: itu yang dipulihkan nanti
				writeProp(inst, prop, entry.value)
			end
		end)
	end)
	if okc then entry.conn = conn end
end
local function unguard(inst, prop)
	local g = guards[inst]
	local entry = g and g[prop]
	if entry then
		if entry.conn then pcall(function() entry.conn:Disconnect() end) end
		g[prop] = nil
	end
	restoreProp(inst, prop)
end
local function clearGuards()
	for _, g in pairs(guards) do
		for _, entry in pairs(g) do
			if entry.conn then pcall(function() entry.conn:Disconnect() end) end
		end
	end
	guards = {}
end

local function isHub(inst)
	for _, name in ipairs(HUB_ROOTS) do
		local root = Workspace:FindFirstChild(name)
		if root and inst:IsDescendantOf(root) then return true end
	end
	return false
end

-- ===== menurunkan satu instans =====
local function degrade(inst)
	local cn = inst.ClassName
	if cn == "ParticleEmitter" then
		setProp(inst, "Enabled", false)
		setProp(inst, "Rate", 0)
		setProp(inst, "Lifetime", NumberRange.new(0)) -- :Emit() tetap dipanggil game, tapi partikel langsung mati
	elseif SWITCH_OFF[cn] then
		setProp(inst, "Enabled", false)
	elseif POST[cn] or cn == "Clouds" then
		guard(inst, "Enabled", false)
	elseif cn == "Atmosphere" then
		guard(inst, "Density", 0)
		guard(inst, "Offset", 0)
		guard(inst, "Haze", 0)
		guard(inst, "Glare", 0)
	elseif cn == "Sky" then
		guard(inst, "StarCount", 0)
		guard(inst, "CelestialBodiesShown", false)
	elseif cn == "Decal" or cn == "Texture" then
		setProp(inst, "Transparency", 1)
	elseif cn == "SurfaceAppearance" then
		local parent = inst.Parent
		if parent then
			detached[#detached + 1] = inst
			detachedParent[inst] = parent
			pcall(setP, inst, "Parent", nil)
		end
	elseif inst:IsA("BasePart") then
		if cn == "Terrain" then return end
		setProp(inst, "CastShadow", false)
		setProp(inst, "Material", Enum.Material.SmoothPlastic)
		setProp(inst, "Reflectance", 0)
		setProp(inst, "MaterialVariant", "")
		if cn == "MeshPart" or cn == "UnionOperation" then
			setProp(inst, "RenderFidelity", Enum.RenderFidelity.Performance)
		end
	elseif inst:IsA("Model") then
		setProp(inst, "LevelOfDetail", Enum.ModelLevelOfDetail.StreamingMesh)
	end
end

-- ===== pengaturan global (Lighting, Terrain, kualitas) =====
local function applyGlobals()
	guard(Lighting, "GlobalShadows", false)
	guard(Lighting, "ShadowSoftness", 0)
	guard(Lighting, "EnvironmentDiffuseScale", 0)
	guard(Lighting, "EnvironmentSpecularScale", 0)
	guard(Lighting, "FogEnd", 1e9)
	guard(Lighting, "Technology", Enum.Technology.Compatibility) -- tingkat pencahayaan terendah; butuh sethiddenproperty, kalau tidak ada dilewati
	local terrain = Workspace:FindFirstChildOfClass("Terrain")
	if terrain then
		guard(terrain, "WaterWaveSize", 0)
		guard(terrain, "WaterWaveSpeed", 0)
		guard(terrain, "WaterReflectance", 0)
		guard(terrain, "Decoration", false) -- rumput terrain; butuh sethiddenproperty
	end
end
local function setQuality(on)
	pcall(function()
		local r = settings().Rendering
		if on then
			if origQuality == nil then origQuality = r.QualityLevel end
			if r.QualityLevel ~= Enum.QualityLevel.Level01 then r.QualityLevel = Enum.QualityLevel.Level01 end
		elseif origQuality ~= nil then
			r.QualityLevel = origQuality
			origQuality = nil
		end
	end)
end
local function apply3d()
	pcall(function() RunService:Set3dRenderingEnabled(not hide3d) end)
end

-- ===== pemindaian dunia (dipecah per bingkai supaya tidak membekukan game) =====
local function scanWorld(myGen, myScan)
	for _, inst in ipairs(Lighting:GetDescendants()) do pcall(degrade, inst) end
	local list = Workspace:GetDescendants()
	for i = 1, #list do
		if gen ~= myGen or scanId ~= myScan or not active then return end
		local inst = list[i]
		if inst.Parent and not isHub(inst) then pcall(degrade, inst) end
		if i % CHUNK == 0 then task.wait() end
	end
end
local function enqueue(inst)
	if active then
		qTail += 1
		queue[qTail] = inst
	end
end
local function queueLoop(myGen)
	while alive and active and gen == myGen do
		local n = 0
		while qHead <= qTail and n < QUEUE_PER_FRAME do
			local inst = queue[qHead]
			queue[qHead] = nil
			qHead += 1
			n += 1
			if inst.Parent and not isHub(inst) then pcall(degrade, inst) end
		end
		if qHead > qTail then queue, qHead, qTail = {}, 1, 0 end
		task.wait()
	end
end
local function maintainLoop(myGen)
	while alive and active and gen == myGen do
		task.wait(2)
		if alive and active and gen == myGen then setQuality(true) end -- mode kualitas otomatis bisa menaikkannya lagi
	end
end

local function turnOn()
	if active or not alive then return end
	active = true
	gen += 1
	scanId += 1
	local myGen, myScan = gen, scanId
	setQuality(true)
	applyGlobals()
	addedConns[#addedConns + 1] = Workspace.DescendantAdded:Connect(enqueue)
	addedConns[#addedConns + 1] = Lighting.DescendantAdded:Connect(enqueue)
	task.spawn(scanWorld, myGen, myScan)
	task.spawn(queueLoop, myGen)
	task.spawn(maintainLoop, myGen)
end

local function turnOff()
	if not active then return end
	active = false
	gen += 1
	scanId += 1
	local myGen = gen
	for _, c in ipairs(addedConns) do pcall(function() c:Disconnect() end) end
	addedConns = {}
	clearGuards()
	queue, qHead, qTail = {}, 1, 0
	setQuality(false)
	task.spawn(function()
		local list = {}
		for inst in pairs(saved) do list[#list + 1] = inst end
		for i = 1, #list do
			if gen ~= myGen then return end -- dinyalakan lagi di tengah jalan: sisanya tetap tercatat
			restoreInst(list[i])
			if i % CHUNK == 0 then task.wait() end
		end
		for i = 1, #detached do
			local sa = detached[i]
			local parent = detachedParent[sa]
			if parent and parent:IsDescendantOf(game) then pcall(setP, sa, "Parent", parent) end
		end
		detached = {}
	end)
end

-- ===== GUI =====
local card = UI.card(page, "LOW GRAPHIC")
UI.toggle(card, "Low Graphic", function() return active end, function()
	if active then turnOff() else turnOn() end
end)
UI.toggle(card, "Matikan Render 3D (AFK)", function() return hide3d end, function()
	hide3d = not hide3d
	apply3d()
end)

env.JestGfxCleanup = function()
	if not alive then return end
	alive = false
	turnOff()
	if hide3d then pcall(function() RunService:Set3dRenderingEnabled(true) end) end
	env.JestGfxCleanup = nil
end
return true
end

-- ===================================================================
-- FITUR DIVING
-- ESP Finds, Auto Collect, Auto Napas untuk semua role.
-- Auto Favorit dan Auto Jual khusus Premium/Owner.
-- ===================================================================
local function startDiving(UI, page)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
local ProximityPromptService = game:GetService("ProximityPromptService")

local env = (getgenv and getgenv()) or _G
if env.JestDiveCleanup then pcall(env.JestDiveCleanup) end

local player = Players.LocalPlayer
local Theme, make = UI.theme, UI.make
local locked = Role.limited

local function load(...)
	local node = ReplicatedStorage
	for _, name in { ... } do
		node = node:WaitForChild(name, 10)
		if not node then error("modul Diving tidak ditemukan: " .. name) end
	end
	return require(node)
end
local Config = load("Shared", "Data", "Diving")
local FindRules = load("Shared", "Modules", "FindRules")
local DivingRules = load("Shared", "Modules", "DivingRules")

local SURFACE_SPEED = 45 -- stud/detik saat naik mengambil napas
local COLLECT_AIR_LIMIT = 5 -- detik sisa udara sebelum pulang ke checkpoint
local SELL_DEPTH = math.min(10, Config.SELLER_REACH - 6) -- stud di bawah Bang Juned
local MAX_HIGHLIGHTS = 20 -- Roblox membatasi jumlah Highlight yang tampil bersamaan

local State = {
	alive = true, esp = false, collect = false, favorite = false, sell = false,
	sellRequest = false, breath = true,
	collectRarity = {}, favRarity = {}, sellLimit = nil, priority = "Rarity",
}
local connections, spots, prompts, blacklist = {}, {}, {}, {}
local sellerPos, checkpoint
local moving = false

local function track(c) table.insert(connections, c) return c end
-- tanpa kotak log di tab; print dibungkam oleh hub, sama seperti pesan Auto Pancing
local function status(text) print("[Diving] " .. text) end

local function parts()
	local c = player.Character
	local h = c and c:FindFirstChildOfClass("Humanoid")
	local r = c and c:FindFirstChild("HumanoidRootPart")
	if h and r and h.Health > 0 then return c, h, r end
	return nil
end

----------------------------------------------------------------- akses store gim
local store

local function isLive(fn)
	local ok, src = pcall(debug.info, fn, "s")
	return ok and type(src) == "string" and src:find("DivingServiceClient") ~= nil
end

local function getStore()
	if store and isLive(store.sell) then return store end
	local ok, s = pcall(function() return require(ReplicatedStorage.Game.Stores.DivingStore) end)
	if ok and s and isLive(s.sell) then store = s return s end
	if getgc then
		for _, v in getgc(true) do
			if type(v) == "table" then
				local sell = rawget(v, "sell")
				if type(sell) == "function" and rawget(v, "bag") and rawget(v, "sale") and isLive(sell) then
					store = v
					return v
				end
			end
		end
	end
	return nil
end

local function getBag()
	local s = getStore()
	if not s then return nil end
	local ok, bag = pcall(s.bag)
	return ok and type(bag) == "table" and bag or nil
end

local function infoOf(id)
	return id and FindRules.base({ id = id }) or nil
end

local function groupOf(id)
	local base = infoOf(id)
	return base and base.group or nil, base and base.name or id
end

----------------------------------------------------------------- favorit
local lastFavSent = 0

local function protecting()
	return State.favorite and next(State.favRarity) ~= nil
end

local function unprotectedCount()
	local bag = getBag()
	if not bag then return nil end
	local n = 0
	for _, e in bag do
		if State.favRarity[groupOf(e.find.id) or ""] and not e.find.favorite then n += 1 end
	end
	return n
end

local function favoritePass()
	if locked or not protecting() then return false end
	local bag, s = getBag(), getStore()
	if not bag or not s then return false end
	local sent = false
	for _, entry in bag do
		local find = entry.find
		if State.favRarity[groupOf(find.id) or ""] and not find.favorite then
			s.favorite(FindRules.key(find), true)
			sent = true
		end
	end
	if sent then lastFavSent = os.clock() end
	return sent
end

----------------------------------------------------------------- deteksi spot
local function positionOf(inst)
	if inst:IsA("BasePart") then return inst.Position end
	if inst:IsA("Model") then return inst:GetPivot().Position end
	if inst:IsA("Attachment") then return inst.WorldPosition end
	return nil
end

local function clearVisual(entry)
	if entry.visual then
		for _, o in entry.visual.all do o:Destroy() end
		entry.visual = nil
	end
end

local function scanSpots()
	local seen, list = {}, {}
	for _, v in CollectionService:GetTagged(Config.SPOT_TAG) do seen[v] = true end
	local folder = workspace:FindFirstChild(Config.FOLDER, true)
	if folder then
		for _, v in folder:GetChildren() do seen[v] = true end
	end
	for inst in seen do
		local pos = inst:IsDescendantOf(workspace) and positionOf(inst)
		if pos then
			local id = inst:GetAttribute(Config.FIND_ATTRIBUTE)
			if type(id) ~= "string" then
				local child = inst:FindFirstChildWhichIsA("Instance")
				id = child and child:GetAttribute(Config.FIND_ATTRIBUTE)
			end
			local key = string.format("%d,%d,%d", math.round(pos.X), math.round(pos.Y), math.round(pos.Z))
			list[key] = { pos = pos, id = type(id) == "string" and id or nil, inst = inst }
		end
	end
	local _, _, root = parts()
	for key, new in list do
		local old = spots[key]
		if old and old.id == new.id then
			old.inst, old.seen = new.inst, os.clock()
		else
			if old then clearVisual(old) end
			new.seen = os.clock()
			spots[key] = new
		end
	end
	for key, s in spots do
		if not list[key] then
			s.inst = nil
			local near = root and (s.pos - root.Position).Magnitude < 60
			if near or os.clock() - s.seen > 300 then
				clearVisual(s)
				spots[key] = nil
			end
		end
	end
end

----------------------------------------------------------------- prompt
local shownPrompts = {}
track(ProximityPromptService.PromptShown:Connect(function(p) shownPrompts[p] = true end))
track(ProximityPromptService.PromptHidden:Connect(function(p) shownPrompts[p] = nil end))

local function addObject(v)
	if v:IsA("ProximityPrompt") then prompts[v] = true end
end
for _, v in workspace:GetDescendants() do addObject(v) end
track(workspace.DescendantAdded:Connect(addObject))

----------------------------------------------------------------- ESP
local espFolder = Instance.new("Folder")
espFolder.Name = "JestDiveESP"
espFolder.Parent = workspace

local COLORS = {
	Common = Color3.fromRGB(225, 230, 235),
	Rare = Color3.fromRGB(70, 170, 255),
	Treasure = Color3.fromRGB(255, 196, 40),
}
local UNKNOWN_COLOR = Color3.fromRGB(215, 100, 255)

local function createVisual(pos, color)
	local anchor = make("Part", {
		Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false,
		Transparency = 1, Size = Vector3.one, Position = pos,
	}, espFolder)
	local marker = make("SphereHandleAdornment", {
		Adornee = anchor, AlwaysOnTop = true, ZIndex = 5, Radius = 0.35, Transparency = 0.3, Color3 = color,
	}, espFolder)
	local board = make("BillboardGui", {
		Adornee = anchor, AlwaysOnTop = true, Size = UDim2.fromOffset(90, 14), StudsOffset = Vector3.new(0, 1.5, 0),
	}, anchor)
	-- Teks kecil tanpa kotak; UIScale mengecilkannya saat kita menjauh
	local label = make("TextLabel", {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Font = Enum.Font.GothamBold,
		TextSize = 10, TextColor3 = color, TextStrokeTransparency = 0.4,
	}, board)
	return {
		anchor = anchor,
		marker = marker,
		label = label,
		board = board,
		scale = make("UIScale", {}, label),
		all = { marker, anchor },
	}
end

local function hasVisibleGeometry(inst)
	if inst:IsA("BasePart") then return inst.Transparency < 0.95 end
	for _, p in inst:GetDescendants() do
		if p:IsA("BasePart") and p.Transparency < 0.95 then return true end
	end
	return false
end

local function setHighlight(visual, inst, color, on)
	if on and inst and hasVisibleGeometry(inst) then
		if not visual.highlight then
			visual.highlight = make("Highlight", {
				FillColor = color, OutlineColor = color, FillTransparency = 0.6,
				DepthMode = Enum.HighlightDepthMode.AlwaysOnTop,
			}, espFolder)
			table.insert(visual.all, visual.highlight)
		end
		visual.highlight.Adornee = inst
		visual.highlight.Enabled = true
	elseif visual.highlight then
		visual.highlight.Enabled = false
	end
	-- Titik penanda hanya dipakai bila objek tidak bisa di-highlight
	visual.marker.Visible = not (visual.highlight and visual.highlight.Enabled)
end

local function updateEsp()
	local _, _, root = parts()
	local origin = root and root.Position or workspace.CurrentCamera.CFrame.Position
	local shown = {}
	for _, s in spots do
		if State.esp then
			local info = infoOf(s.id)
			local color = COLORS[info and info.group] or UNKNOWN_COLOR
			s.visual = s.visual or createVisual(s.pos, color)
			local studs = (s.pos - origin).Magnitude
			local meters = math.floor(studs * Config.METRES)
			s.visual.label.Text = string.format("%s · %dm", info and info.name or s.id or "?", meters)
			s.visual.scale.Scale = math.clamp(30 / math.max(studs, 1), 0.65, 1)
			table.insert(shown, { visual = s.visual, inst = s.inst, color = color, dist = meters })
		else
			clearVisual(s)
		end
	end
	table.sort(shown, function(a, b) return a.dist < b.dist end)
	for i, item in shown do
		setHighlight(item.visual, item.inst, item.color, i <= MAX_HIGHLIGHTS)
	end
end

----------------------------------------------------------------- gerak
local function hold(root, pos)
	root.CFrame = CFrame.new(pos) * root.CFrame.Rotation
	root.AssemblyLinearVelocity = Vector3.zero
end

local function holdAt(pos)
	local _, _, root = parts()
	if not root then return false end
	moving = true
	hold(root, pos)
	RunService.Heartbeat:Wait()
	return true
end

local function release()
	moving = false
end

local function glide(goal, speed, keepGoing)
	moving = true
	local _, _, root = parts()
	while root and root.Parent and State.alive and keepGoing() do
		local delta = goal - root.Position
		if delta.Magnitude < 1.5 then moving = false return true end
		local dt = RunService.Heartbeat:Wait()
		hold(root, root.Position + delta.Unit * math.min(delta.Magnitude, speed * math.min(dt, 0.1)))
	end
	moving = false
	return false
end

track(RunService.Stepped:Connect(function()
	local c = parts()
	if c and moving then
		for _, p in c:GetDescendants() do
			if p:IsA("BasePart") then p.CanCollide = false end
		end
	end
end))

----------------------------------------------------------------- napas & checkpoint
local function airLeft()
	local start, air = player:GetAttribute(Config.DIVE_START), player:GetAttribute(Config.DIVE_AIR)
	if type(start) == "number" and type(air) == "number" then
		return math.max(0, air - (workspace:GetServerTimeNow() - start))
	end
	return nil
end

-- Checkpoint = posisi terakhir berdiri di darat (bukan di dalam danau)
track(RunService.Heartbeat:Connect(function()
	local _, hum, root = parts()
	if moving or not root or airLeft() then return end
	if hum.FloorMaterial == Enum.Material.Air or hum:GetState() == Enum.HumanoidStateType.Swimming then return end
	local p = root.Position
	if DivingRules.inLake(p.X, p.Z) and p.Y < Config.SURFACE + 1 then return end
	checkpoint = root.CFrame
end))

local function needAir()
	local left = airLeft()
	local _, _, root = parts()
	if not (left and root) then return false end
	if State.collect then return left < COLLECT_AIR_LIMIT end
	if not State.breath then return false end
	return left < math.max(0, Config.SURFACE - root.Position.Y) / SURFACE_SPEED + 4
end

local function recoverAir()
	local _, _, root = parts()
	if not root then return end
	local holdPos
	if State.collect and checkpoint then
		status("Udara menipis, kembali ke checkpoint darat.")
		root.CFrame = checkpoint
		root.AssemblyLinearVelocity = Vector3.zero
		release()
	else
		status("Naik mengambil napas...")
		holdPos = Vector3.new(root.Position.X, Config.SURFACE + 2, root.Position.Z)
		glide(holdPos, SURFACE_SPEED, function() return State.breath or State.collect end)
	end
	local started = os.clock()
	while State.alive and airLeft() and os.clock() - started < 8 do
		if holdPos then
			if not holdAt(holdPos) then break end
		else
			task.wait(0.2)
		end
	end
	release()
	task.wait(0.5)
end

----------------------------------------------------------------- auto collect
local function promptNear(pos)
	local best, bestDist = nil, Config.PICK_REACH
	for p in prompts do
		if not p.Parent then
			prompts[p] = nil
		elseif p.Enabled then
			local at = positionOf(p.Parent)
			local d = at and (at - pos).Magnitude
			if d and d <= bestDist then best, bestDist = p, d end
		end
	end
	return best
end

local function nextSpot()
	local _, _, root = parts()
	if not root then return nil end
	local best, bestKey, bestA, bestB, bestDist
	for key, s in spots do
		local info = infoOf(s.id)
		if info and State.collectRarity[info.group] and (blacklist[key] or 0) < os.clock() then
			local rank = table.find(Config.GROUPS, info.group) or 0
			local a, b = rank, info.price
			if State.priority == "Harga" then a, b = info.price, rank end
			local d = (s.pos - root.Position).Magnitude
			if not best or a > bestA or (a == bestA and (b > bestB or (b == bestB and d < bestDist))) then
				best, bestKey, bestA, bestB, bestDist = s, key, a, b, d
			end
		end
	end
	return best, bestKey
end

local function sellDue()
	if locked or not State.sell then return false end
	local bag = getBag()
	if not bag or #bag < (State.sellLimit or Config.BAG_SIZE) then return false end
	for _, e in bag do
		if not e.find.favorite then return true end
	end
	return false
end

-- Pengambilan berhenti begitu target jual tercapai, supaya jual didahulukan
local function canContinue()
	return State.alive and State.collect and not needAir() and not sellDue()
end

local function stay(pos, seconds)
	local untilTime = os.clock() + seconds
	repeat
		if not (canContinue() and holdAt(pos)) then return false end
	until os.clock() >= untilTime
	return true
end

local function bagCount()
	local bag = getBag()
	return bag and #bag or 0
end

local function tryPickup(goal, spotPos, before)
	-- Beri waktu server menerima posisi baru sebelum menahan prompt
	if not stay(goal, 0.6) then return false, "batal" end
	if bagCount() > before then return true end

	local prompt, started = nil, os.clock()
	repeat
		if not (canContinue() and holdAt(goal)) then return false, "batal" end
		local camera = workspace.CurrentCamera
		camera.CFrame = CFrame.lookAt(camera.CFrame.Position, spotPos)
		prompt = promptNear(spotPos)
		if prompt then prompt.RequiresLineOfSight = false end
	until (prompt and (shownPrompts[prompt] or os.clock() - started > 1)) or os.clock() - started > 2
	if not prompt then return false, "prompt" end

	prompt:InputHoldBegin()
	local untilTime = os.clock() + math.max(prompt.HoldDuration, Config.PICK_HOLD) + 0.2
	while os.clock() < untilTime do
		if not (canContinue() and holdAt(goal)) then
			prompt:InputHoldEnd()
			return false, "batal"
		end
	end
	prompt:InputHoldEnd()
	local waitFrom = os.clock()
	repeat
		if not holdAt(goal) then return false, "batal" end
		if bagCount() > before then return true end
	until os.clock() - waitFrom > 2
	return false, "ditolak"
end

local lastPickPos, lastPickAt

-- Hanya memindahkan bila kita masih di air, agar tidak mengganggu saat berjalan di darat
local function returnToCheckpoint(message)
	local _, _, root = parts()
	if not root then return end
	local p = root.Position
	local inWater = airLeft() or (DivingRules.inLake(p.X, p.Z) and p.Y < Config.SURFACE + 1)
	if inWater and checkpoint then
		root.CFrame = checkpoint
		root.AssemblyLinearVelocity = Vector3.zero
	end
	status(checkpoint and message or "Checkpoint belum ada. Berdiri di darat sekali.")
end

local function collectOne()
	local bag = getBag()
	if bag and #bag >= math.max(Config.BAG_SIZE, State.sellLimit or 0) then
		returnToCheckpoint("Tas penuh, menunggu di checkpoint.")
		return
	end
	if not next(State.collectRarity) then status("Pilih rarity pada dropdown Ambil.") return end
	local s, key = nextSpot()
	if not s then returnToCheckpoint("Target habis, menunggu Finds spawn di checkpoint.") return end
	local _, name = groupOf(s.id)
	status("Teleport ke " .. tostring(name))
	local goal = s.pos + Vector3.new(0, 3, 0)
	local before = bagCount()
	local ok, why = false, nil

	for attempt = 1, 3 do
		if attempt > 1 then
			status(string.format("Mengulang %s (%d/3)", tostring(name), attempt))
			-- Teleport ulang: naik sebentar lalu kembali agar prompt muncul lagi
			if not stay(goal + Vector3.new(0, 14, 0), 0.4) then why = "batal" break end
		end
		ok, why = tryPickup(goal, s.pos, before)
		if ok or why == "batal" then break end

		-- Aturan jarak server (Config.PICK_CHECK): bila ditolak, tunggu jeda yang wajar
		if why == "ditolak" and lastPickPos then
			local check = Config.PICK_CHECK
			local travel = math.max(0, (s.pos - lastPickPos).Magnitude - 2 * check.reach) / check.under
			local remaining = lastPickAt + travel - os.clock()
			if remaining > 0 and not stay(goal, remaining) then why = "batal" break end
		end
	end
	release()

	if ok then
		lastPickPos, lastPickAt = s.pos, os.clock()
		status("Berhasil mengambil " .. tostring(name))
		clearVisual(s)
		spots[key] = nil
	elseif why == "prompt" then
		blacklist[key] = os.clock() + 30
		status("Prompt tidak ditemukan di " .. tostring(name))
	elseif why == "ditolak" then
		blacklist[key] = os.clock() + 20
		status("Gagal mengambil " .. tostring(name))
	end
end

----------------------------------------------------------------- jual
local function findSeller()
	for _, v in CollectionService:GetTagged(Config.SELLER_TAG) do
		local pos = v:IsDescendantOf(workspace) and positionOf(v)
		if pos then sellerPos = pos end
	end
	return sellerPos
end

local function requestSell()
	if locked then return false, "terkunci" end
	local s = getStore()
	if not s then return false, "store" end
	if protecting() and unprotectedCount() ~= 0 then return false, "ada incaran belum favorit" end
	local old = s.sale()
	local oldId = old and old.id
	s.sell({ kind = "all" }, nil)
	local started = os.clock()
	while os.clock() - started < 4 do
		local result = s.sale()
		if result and result.id ~= oldId then return result.ok, result.why, result.count end
		task.wait(0.1)
	end
	return false, "timeout"
end

local function sellNow(manual)
	local function wanted() return State.alive and (manual or State.sell) end

	-- Gim membatalkan tanda favorit yang tidak dikonfirmasi server setelah 5 detik,
	-- jadi status favorit baru dipercaya 8 detik setelah pengiriman terakhir.
	if protecting() then
		local started = os.clock()
		repeat
			favoritePass()
			if os.clock() - lastFavSent >= 8 then break end
			status("Menunggu favorit terkonfirmasi...")
			task.wait(0.5)
		until os.clock() - started > 30 or not wanted() or not protecting() or needAir()
		if not wanted() or not protecting() or needAir() then return false end
		if os.clock() - lastFavSent < 8 or unprotectedCount() ~= 0 then
			status("Jual DIBATALKAN: favorit belum terkonfirmasi.")
			return false
		end
	end

	status("Menjual dari jarak jauh...")
	local ok, why, count = requestSell()
	if ok then status("Terjual " .. tostring(count) .. " barang.") return true end
	if why ~= "far" and why ~= "timeout" then
		status("Jual ditolak: " .. tostring(why))
		return false
	end

	local target = findSeller()
	if not target then
		status("Bang Juned belum termuat. Dekati dia sekali.")
		return false
	end
	local _, _, root = parts()
	if not root then return false end
	local back = root.CFrame
	local under = target - Vector3.new(0, SELL_DEPTH, 0)
	local holding = true
	moving = true
	local keeper = track(RunService.Heartbeat:Connect(function()
		local _, _, r = parts()
		if r and holding then hold(r, under) end
	end))
	local ran, err = pcall(function()
		for attempt = 1, 3 do
			task.wait(1.2)
			if not wanted() then ok, why = false, "dibatalkan" break end
			ok, why, count = requestSell()
			if ok or why ~= "far" then break end
			status("Masih jauh, mencoba lagi " .. attempt)
		end
	end)
	if not ran then ok, why = false, tostring(err) end
	holding = false
	keeper:Disconnect()
	table.remove(connections, table.find(connections, keeper) or #connections + 1)
	local _, _, r = parts()
	if r then r.CFrame = back r.AssemblyLinearVelocity = Vector3.zero end
	release()
	status(ok and ("Terjual " .. tostring(count) .. " barang.") or ("Gagal menjual: " .. tostring(why)))
	return ok
end

----------------------------------------------------------------- GUI (komponen & tema hub)
local mainCard = UI.card(page, "DIVING")

local function toggle(card, text, key)
	UI.toggle(card, text, function() return State[key] end, function() State[key] = not State[key] end)
end

-- selected = tabel (pilihan ganda); single = nama kunci State (pilihan tunggal)
local function dropdown(card, title, options, selected, single)
	local head = UI.place(card, UI.rawButton(nil, "", UDim2.new(1, 0, 0, 34), "plain"))
	local list = UI.place(card, make("Frame", {
		Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = Theme.cream,
		BorderSizePixel = 0, Visible = false,
	}, nil))
	UI.corner(list, 8)
	UI.padding(list, 4, 4)
	make("UIListLayout", { Padding = UDim.new(0, 3), SortOrder = Enum.SortOrder.LayoutOrder }, list)
	local rows = {}
	local function paint()
		local picked = {}
		for _, name in options do
			local on
			if single then on = State[single] == name else on = selected[name] == true end
			if on then table.insert(picked, name) end
			rows[name].Text = (on and "  ☑  " or "  ☐  ") .. name
			rows[name].BackgroundColor3 = on and Theme.yellow or Theme.white
			rows[name].TextColor3 = on and Theme.onAccent or Theme.text
		end
		local text = #picked == 0 and "belum dipilih" or (#picked <= 2 and table.concat(picked, ", ") or (#picked .. " dipilih"))
		head.Text = title .. ": " .. text .. (list.Visible and "  ▲" or "  ▼")
	end
	for i, name in options do
		local row = UI.rawButton(list, "", UDim2.new(1, 0, 0, 28), "plain")
		row.LayoutOrder = i
		row.TextXAlignment = Enum.TextXAlignment.Left
		rows[name] = row
		track(row.Activated:Connect(function()
			if single then
				State[single] = name
				list.Visible = false
			else
				selected[name] = not selected[name] or nil
			end
			paint()
		end))
	end
	track(head.Activated:Connect(function() list.Visible = not list.Visible paint() end))
	paint()
end

toggle(mainCard, "ESP Finds", "esp")
toggle(mainCard, "Auto napas", "breath")

local collectCard = UI.card(page, "AUTO COLLECT")
toggle(collectCard, "Auto collect", "collect")
dropdown(collectCard, "Ambil", Config.GROUPS, State.collectRarity)
dropdown(collectCard, "Prioritas", { "Rarity", "Harga" }, nil, "priority")

-- ===== gerbang role: untuk Basic, kontrol Auto Favorit & Auto Jual TIDAK PERNAH dibangun =====
if locked then
	UI.lockNotice(page, "FAVORIT & JUAL TERKUNCI")
else
	local favCard = UI.card(page, "AUTO FAVORIT")
	toggle(favCard, "Auto favorit", "favorite")
	dropdown(favCard, "Favorit", Config.GROUPS, State.favRarity)

	local sellCard = UI.card(page, "AUTO JUAL")
	toggle(sellCard, "Auto jual", "sell")
	local limitRow = UI.place(sellCard, make("Frame", { Size = UDim2.new(1, 0, 0, 36), BackgroundColor3 = Theme.cream, BorderSizePixel = 0 }, nil))
	UI.corner(limitRow, 8)
	UI.label(limitRow, {
		Position = UDim2.fromOffset(10, 0), Size = UDim2.new(1, -90, 1, 0),
		Text = ("Jual saat tas berisi (kosong = %d)"):format(Config.BAG_SIZE),
	})
	local limitBox = make("TextBox", {
		Position = UDim2.new(1, -74, 0, 4), Size = UDim2.fromOffset(70, 28), BackgroundColor3 = Theme.white,
		TextColor3 = Theme.text, Text = "", PlaceholderText = "jumlah", TextSize = 14,
		Font = Enum.Font.GothamBold, BorderSizePixel = 0, ClearTextOnFocus = false,
	}, limitRow)
	UI.corner(limitBox, 8)
	UI.stroke(limitBox, Theme.yellowDeep, 1)
	track(limitBox.FocusLost:Connect(function()
		local n = tonumber(limitBox.Text)
		State.sellLimit = n and n >= 1 and n < math.huge and math.floor(n) or nil
		limitBox.Text = State.sellLimit and tostring(State.sellLimit) or ""
	end))
	UI.button(sellCard, "Jual sekarang", "yellow", function()
		State.sellRequest = true
		status("Penjualan diantrekan.")
	end)
end

----------------------------------------------------------------- penutupan (satu jalur)
env.JestDiveCleanup = function()
	if not State.alive then return end
	State.alive, State.collect, State.sell, State.favorite = false, false, false, false
	State.esp, State.breath, State.sellRequest = false, false, false
	moving = false
	for _, c in connections do c:Disconnect() end
	espFolder:Destroy()
	env.JestDiveCleanup = nil
end

----------------------------------------------------------------- loop utama
task.spawn(function()
	while State.alive do
		local ok, err = pcall(function() scanSpots() findSeller() updateEsp() end)
		if not ok and State.alive then status("Error scan: " .. tostring(err)) end
		task.wait(0.5)
	end
end)

-- Napas, favorit, jual, dan ambil berjalan berurutan agar tidak saling bentrok
task.spawn(function()
	while State.alive do
		local ok, err = pcall(function()
			if not parts() then return end
			if needAir() then recoverAir() return end
			if (State.favorite or State.sell or State.sellRequest or State.collect) and not getStore() then
				State.sellRequest = false
				status("Store gim tidak terjangkau dari executor ini.")
				return
			end
			if State.favorite and not locked then favoritePass() end
			if State.sellRequest and not locked then
				State.sellRequest = false
				sellNow(true)
				return
			end
			-- Jual didahulukan: selama target tercapai, Auto Collect menunggu sampai terjual
			if sellDue() then
				if not sellNow(false) then task.wait(3) end
				return
			end
			if State.collect then collectOne() end
		end)
		if not ok then
			release()
			warn("[JestHub] diving:", err)
			status("Error: " .. tostring(err))
		end
		task.wait(0.2)
	end
end)
return true
end

-- ===================================================================
-- MULAI DAN PENUTUPAN
-- ===================================================================
env.JestHubCleanup = function()
	if not UI.alive then return end
	UI.alive = false
	if env.FishAutoCleanup then pcall(env.FishAutoCleanup) end
	if env.MazeNavCleanup then pcall(env.MazeNavCleanup) end
	if env.HuntCleanup then pcall(env.HuntCleanup) end
	if env.JestTagCleanup then pcall(env.JestTagCleanup) end
	if env.JestGfxCleanup then pcall(env.JestGfxCleanup) end
	if env.JestDiveCleanup then pcall(env.JestDiveCleanup) end
	for _, c in ipairs(hubConnections) do pcall(function() c:Disconnect() end) end
	pcall(function() gui:Destroy() end)
	env.JestHubCleanup = nil
	env.CipowHubCleanup = nil
end
env.CipowHubCleanup = env.JestHubCleanup -- alias lama, kalau ada script lain yang masih memanggilnya

-- satu fitur gagal dimuat tidak mematikan fitur lain
-- ===================================================================
-- ADD ROLE (khusus Owner): menulis role ke Firebase. Yang menentukan boleh
-- tidaknya menulis adalah aturan database (UID admin), bukan tab ini.
-- ===================================================================
local function startRoleAdmin(UI, page)
local HttpService = game:GetService("HttpService")
local lp = game:GetService("Players").LocalPlayer
local Theme, make = UI.theme, UI.make
local send = (syn and syn.request) or (http and http.request) or request or http_request
	or (fluxus and fluxus.request) or (krnl and krnl.request)
local rolesBase = (string.gsub(PRESENCE_URL, "/+$", "")) .. "/jesthubRoles"

if FIREBASE_API_KEY == "" or not send then
	local card = UI.card(page, "ADD ROLE")
	UI.status(card, 70).Text = FIREBASE_API_KEY == ""
		and "Belum aktif: isi FIREBASE_API_KEY di bagian atas script, lalu execute ulang."
		or "Executor ini tidak mendukung request()."
	return true
end

local idToken, expiresAt, busy = nil, 0, false

local function input(card, hint, secret)
	local box = UI.place(card, make("TextBox", {
		Size = UDim2.new(1, 0, 0, 32), BackgroundColor3 = Theme.cream, BorderSizePixel = 0, Text = "",
		PlaceholderText = hint, PlaceholderColor3 = Theme.textMuted, TextColor3 = Theme.text, TextSize = 13,
		Font = Enum.Font.GothamMedium, ClearTextOnFocus = false,
	}, nil))
	make("UICorner", { CornerRadius = UDim.new(0, 8) }, box)
	if secret then -- TextBox Roblox tidak punya mode password
		box.TextTransparency = 1
		local dots = make("TextLabel", {
			Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "", TextColor3 = Theme.text,
			TextSize = 13, Font = Enum.Font.GothamBold,
		}, box)
		box:GetPropertyChangedSignal("Text"):Connect(function()
			dots.Text = string.rep("•", #box.Text)
			box.PlaceholderText = hint
		end)
	end
	return box
end

local loginCard = UI.card(page, "LOGIN ADMIN")
local emailBox = input(loginCard, "Email admin")
local passBox = input(loginCard, "Password", true)
local status

local function say(text) status.Text = text end

local function request(method, url, body)
	local ok, res = pcall(send, {
		Url = url, Method = method, Body = body, Headers = { ["Content-Type"] = "application/json" },
	})
	if not ok or not res then return nil, "tidak ada balasan dari server" end
	local code = res.StatusCode or 200
	if code >= 300 then
		local decoded, data = pcall(function() return HttpService:JSONDecode(res.Body) end)
		local err = decoded and type(data) == "table" and data.error
		if type(err) == "table" then err = err.message end
		return nil, tostring(err or ("status " .. code))
	end
	return res.Body or ""
end

local function run(work) -- satu permintaan dalam satu waktu
	if busy then return end
	busy = true
	task.spawn(function()
		local ok, err = pcall(work)
		if not ok then say("Gagal: " .. tostring(err)) end
		busy = false
	end)
end

local function login()
	run(function()
		if emailBox.Text == "" or passBox.Text == "" then say("Isi email dan password.") return end
		say("Login...")
		local body, err = request("POST",
			"https://identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=" .. FIREBASE_API_KEY,
			HttpService:JSONEncode({ email = emailBox.Text, password = passBox.Text, returnSecureToken = true }))
		if not body then say("Login gagal: " .. err) return end
		local data = HttpService:JSONDecode(body)
		idToken, expiresAt = data.idToken, os.clock() + (tonumber(data.expiresIn) or 3600) - 60
		passBox.Text = ""
		say("Login berhasil. Berlaku sekitar 1 jam.")
	end)
end

local nameBox

local function setRole(tier) -- tier nil = hapus dari daftar (jadi Free)
	run(function()
		local name = string.match(nameBox.Text, "^%s*(.-)%s*$")
		if #name < 3 or #name > 20 or not string.match(name, "^[%w_]+$") then
			say("Username tidak valid (3-20 huruf, angka, atau _). Jangan pakai Display Name.")
			return
		end
		local low = string.lower(name)
		if low == string.lower(lp.Name) and tier ~= "Owner" then
			say("Ditolak: kamu tidak bisa mencopot role Owner milikmu sendiri.")
			return
		end
		if not idToken or os.clock() >= expiresAt then say("Login dulu.") return end
		say("Menyimpan...")
		local url = rolesBase .. "/" .. low .. ".json?auth=" .. idToken
		local body, err
		if tier then
			body, err = request("PUT", url, '"' .. tier .. '"')
		else
			body, err = request("DELETE", url)
		end
		if not body then say("Gagal menyimpan: " .. err) return end
		Role.reload()
		say(name .. " sekarang: " .. (tier or "Free"))
	end)
end

UI.button(loginCard, "Login", "soft", login)

local roleCard = UI.card(page, "ADD ROLE")
nameBox = input(roleCard, "Username Roblox")
UI.button(roleCard, "Jadikan Premium", "soft", function() setRole("Premium") end)
UI.button(roleCard, "Jadikan Basic", "plain", function() setRole("Basic") end)
UI.button(roleCard, "Jadikan Owner", "plain", function() setRole("Owner") end)
UI.button(roleCard, "Blacklist", "danger", function() setRole("Blacklist") end)
UI.button(roleCard, "Hapus (jadi Free)", "plain", function() setRole(nil) end)
status = UI.status(roleCard, 44)
say("Login, isi username, lalu pilih role.")
return true
end

local function start(name, page, fn, ...)
	UI.loading = (UI.loading or 0) + 1
	local ok, result = pcall(fn, UI, page, ...)
	UI.loading -= 1
	if not UI.alive then -- hub ditutup saat fitur masih memuat
		if env.FishAutoCleanup then pcall(env.FishAutoCleanup) end
		if env.MazeNavCleanup then pcall(env.MazeNavCleanup) end
		if env.HuntCleanup then pcall(env.HuntCleanup) end
		if env.JestTagCleanup then pcall(env.JestTagCleanup) end
		if env.JestGfxCleanup then pcall(env.JestGfxCleanup) end
		if env.JestDiveCleanup then pcall(env.JestDiveCleanup) end
		return
	end
	if ok and result then return end
	local why = ok and "modul game tidak termuat (lihat notifikasi)" or tostring(result)
	warn("[JestHub] " .. name .. " gagal: " .. why)
	local card = UI.card(page, name .. " GAGAL DIMUAT")
	UI.status(card, 70).Text = why
end
-- ===== tab Profil: ringan, tidak menyentuh logika pancing/labirin/jual apa pun =====
local function startProfile(UI, page)
	-- ===== kartu avatar: foto profil bawaan Roblox + nama + pill role =====
	local avatarCard = UI.card(page, nil)
	local avatarRow = UI.place(avatarCard, make("Frame", {
		Size = UDim2.new(1, 0, 0, 76), BackgroundTransparency = 1,
	}, nil))

	local avatarImg = make("ImageLabel", {
		Position = UDim2.fromOffset(0, 2), Size = UDim2.fromOffset(72, 72),
		BackgroundColor3 = Theme.cream, Image = "", ScaleType = Enum.ScaleType.Fit,
	}, avatarRow)
	corner(avatarImg, 36) -- bulat penuh, diameter = tinggi/lebar
	stroke(avatarImg, Theme.yellowDeep, 2)
	-- CATATAN KEBENARAN: Players:GetUserThumbnailAsync dengan ThumbnailType.HeadShot
	-- adalah API resmi Roblox untuk foto avatar; ukuran "Size180x180" umum dipakai
	-- tapi belum saya verifikasi lolos tanpa error di eksekutor Delta spesifik ini.
	-- Dibungkus pcall: kalau gagal, lingkaran tetap kosong (krem), tidak error ke GUI lain.
	task.spawn(function()
		local ok, content, isReady = pcall(function()
			return Players:GetUserThumbnailAsync(lp.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size180x180)
		end)
		if ok and content then avatarImg.Image = content end
	end)

	local nameCol = make("Frame", {
		Position = UDim2.fromOffset(84, 0), Size = UDim2.new(1, -84, 0, 76), BackgroundTransparency = 1,
	}, avatarRow)
	label(nameCol, {
		Position = UDim2.fromOffset(0, 2), Size = UDim2.new(1, 0, 0, 20), Text = lp.DisplayName,
		Font = Enum.Font.GothamBlack, TextSize = 16, TextTruncate = Enum.TextTruncate.AtEnd,
	})
	label(nameCol, {
		Position = UDim2.fromOffset(0, 22), Size = UDim2.new(1, 0, 0, 16), Text = "@" .. lp.Name,
		TextSize = 12, TextColor3 = Theme.textMuted, TextTruncate = Enum.TextTruncate.AtEnd,
	})
	local roleColor, roleText = Theme.off, string.upper(Role.tier)
	if Role.tier == "Owner" then roleColor, roleText = Theme.yellowDeep, "👑 OWNER"
	elseif Role.tier == "Premium" then roleColor, roleText = Theme.yellow, "⭐ PREMIUM" end
	local rolePill = make("TextLabel", {
		Position = UDim2.fromOffset(0, 44), Size = UDim2.fromOffset(0, 22), AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = roleColor, Text = "  " .. roleText .. "  ", TextSize = 11, Font = Enum.Font.GothamBold,
		TextColor3 = (Role.tier == "Owner" or Role.tier == "Premium") and Theme.onAccent or Theme.text, BorderSizePixel = 0,
	}, nameCol)
	corner(rolePill, 11)
	FX.pop(rolePill, 0.4, 0.6)
	if not Role.limited then FX.shimmer(rolePill, Color3.fromRGB(225, 225, 225), Color3.new(1, 1, 1), 1.8) end

	-- ===== kartu akun: info lain + catatan whitelist + watermark =====
	local card = UI.card(page, "AKUN")
	local function row(labelText, valueText, valueColor)
		local r = UI.place(card, make("Frame", { Size = UDim2.new(1, 0, 0, 34), BackgroundColor3 = Theme.cream, BorderSizePixel = 0 }, nil))
		corner(r, 8)
		label(r, { Position = UDim2.fromOffset(10, 0), Size = UDim2.new(0.42, 0, 1, 0), Text = labelText, TextSize = 12, TextColor3 = Theme.textMuted })
		local v = label(r, {
			Position = UDim2.new(0.42, 10, 0, 0), Size = UDim2.new(0.58, -20, 1, 0), Text = valueText, TextSize = 13,
			Font = Enum.Font.GothamBold, TextColor3 = valueColor or Theme.text, TextXAlignment = Enum.TextXAlignment.Right,
			TextTruncate = Enum.TextTruncate.AtEnd,
		})
		return v
	end

	-- CATATAN KEBENARAN: GetCountryRegionForPlayerAsync didokumentasikan Roblox
	-- sebagai API untuk script SERVER. Saya belum verifikasi apakah Delta
	-- mengizinkan pemanggilan ini dari sisi klien/executor; kalau gagal,
	-- fallback di bawah ini yang tampil, bukan data yang dipaksakan/dikarang.
	local countryVal = row("Negara", "Memuat...")
	task.spawn(function()
		local ok, region = pcall(function()
			return game:GetService("LocalizationService"):GetCountryRegionForPlayerAsync(lp)
		end)
		if ok and type(region) == "string" and region ~= "" then
			countryVal.Text = region
		else
			countryVal.Text = "Tidak diketahui"
		end
	end)

	UI.place(card, label(nil, {
		Size = UDim2.new(1, 0, 0, 16), Text = AUTHOR_WATERMARK, TextSize = 10,
		TextColor3 = Theme.textMuted, TextXAlignment = Enum.TextXAlignment.Center,
	}))
	return true
end

task.spawn(start, "MANCING", fishPage, startFishing)
task.spawn(start, "LABIRIN", mazePage, startMaze)
task.spawn(start, "HUNTING", huntPage, startHunting)
-- Free hanya Auto Pancing: modul Diving dan Low Graphic tidak pernah dijalankan.
if Role.tier == "Free" then
	UI.lockTab(divePage)
	UI.lockNotice(divePage, "DIVING TERKUNCI")
	UI.lockNotice(gfxSub, "LOW GRAPHIC TERKUNCI")
else
	task.spawn(start, "DIVING", divePage, startDiving)
	task.spawn(start, "GRAFIK", gfxSub, startGraphics)
end
task.spawn(start, "PROFIL", profilePage, startProfile)
task.spawn(start, "TAG", tagSub, startTag)
if rolePage then task.spawn(start, "ADD ROLE", rolePage, startRoleAdmin) end

-- role berubah: tutup hub lama (satu jalur cleanup) lalu bangun ulang dengan role baru
function Role.onChange(tier)
	if not UI.alive then return end -- hub sudah ditutup pengguna: jangan dibuka lagi
	-- tunggu modul selesai memuat, supaya modul lama tidak menutup milik hub baru
	local deadline = os.clock() + 60
	while (UI.loading or 0) > 0 do
		if os.clock() > deadline then return end -- dicoba lagi pada pemeriksaan berikutnya
		task.wait(0.2)
	end
	if not UI.alive then return end
	Role.notify("Role kamu berubah menjadi " .. tier .. ". Fitur diperbarui.")
	env.JestHubCleanup()
	task.spawn(runHub, Role.list)
end

task.spawn(function()
	while UI.alive do
		pcall(applyWindow)
		task.wait(0.5)
	end
end)
applyWindow()
end

runHub()
