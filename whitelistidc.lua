-- Whitelist IDC
-- Upload file ini apa adanya ke:
--   https://raw.githubusercontent.com/masdickygh/thanks4submit/refs/heads/main/whitelistidc.lua
-- JestHUB mengambil file ini lewat HTTP setiap kali di-execute (loadstring),
-- jadi format baris "return { ... }" di bawah ini HARUS tetap sama persis.
--
-- Username dicocokkan TANPA peduli huruf besar/kecil (case-insensitive) dan
-- harus sama persis dengan username Roblox (bukan Display Name).
-- Urutan cek: Owner, lalu Premium, lalu Basic (satu username hanya dihitung
-- di tier tertinggi kalau tercantum di lebih dari satu daftar).
--
-- PENTING: username yang TIDAK ADA di ketiga daftar di bawah akan dianggap
-- tidak terdaftar, dan script akan mencoba menghentikan sesi orang itu
-- (lihat catatan Player:Kick di IndoCamp_HUB.lua). Jadi setiap orang yang
-- boleh pakai JestHUB -- termasuk yang paling rendah aksesnya -- WAJIB ada
-- di salah satu dari ketiga daftar ini, minimal di Basic.

return {
	Owner = {
		"cipowu",
		"",
		"",
	},
	Premium = {
		"officialaet1037",
		"du4rdbruh5598",
		"patricia_onna1",
		"bannedmeplsTalonHAHA",
		"Shannel1818",
		"herpikun",
	},
	Basic = {
		"masdikiid",
		"",
		"",
	},
	Blacklist = {
	"",
},
}
