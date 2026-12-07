--[[
    Sambung Kata Smart AI & Auto-Type v3.1.0 (Open Source - Free)
    Prinsip Utama : DATABASE FIRST -> VALIDATION FIRST -> SELECTION SECOND
    Repository    : https://github.com/sofwanalfariz5-lab/NEW
    UI Library    : WindUI (https://github.com/Footagesus/WindUI)
    KBBI Sources  : prodhokter/dataset-kbbi-indonesia + damzaky/kumpulan-kata-bahasa-indonesia-KBBI
    License       : MIT
]]

-- Cleanup instance lama jika script dijalankan ulang (anti-dobel UI & race condition)
if type(_G._SambungKataCleanup) == "function" then
	pcall(_G._SambungKataCleanup)
	task.wait(0.15)
end

-- Safe service references (kompatibel lintas executor PC & Mobile)
local cloneref = cloneref or clonereference or function(obj)
	return obj
end

local Players = cloneref(game:GetService("Players"))
local VirtualInputManager = cloneref(game:GetService("VirtualInputManager"))
local UserInputService = cloneref(game:GetService("UserInputService"))

local LocalPlayer = Players.LocalPlayer or Players.PlayerAdded:Wait()
local PlayerGui = LocalPlayer:WaitForChild("PlayerGui")

-- Konfigurasi Ekosistem & Multi-Mirror Database KBBI
local REPO_OWNER = "sofwanalfariz5-lab"
local REPO_NAME = "NEW"
local REPO_BRANCH = "main"
local REPO_URL = "https://github.com/" .. REPO_OWNER .. "/" .. REPO_NAME
local SCRIPT_VERSION = "3.1.0"
local CACHE_VERSION = "v3_1"
local CACHE_FOLDER = "SambungKata_DB_" .. CACHE_VERSION

local WINDUI_URLS = {
	"https://raw.githubusercontent.com/Footagesus/WindUI/main/dist/main.lua",
	"https://github.com/Footagesus/WindUI/releases/latest/download/main.lua",
}

local PRIMARY_DB_BASES = {
	"https://raw.githubusercontent.com/" .. REPO_OWNER .. "/" .. REPO_NAME .. "/" .. REPO_BRANCH .. "/database",
	"https://raw.githubusercontent.com/" .. REPO_OWNER .. "/sambung-kata/" .. REPO_BRANCH .. "/database",
}

local UPSTREAM_MIRRORS = {
	damzaky_legacy = "https://raw.githubusercontent.com/damzaky/kumpulan-kata-bahasa-indonesia-KBBI/master/legacy/indonesian-words.txt",
	damzaky_main = "https://raw.githubusercontent.com/damzaky/kumpulan-kata-bahasa-indonesia-KBBI/master/list_1.0.0.txt",
	prodhokter_baku = "https://raw.githubusercontent.com/prodhokter/dataset-kbbi-indonesia/master/kata-baku-tidak-baku.csv",
}

-- Safe HTTP GET lintas executor dengan retry otomatis
local function safeHttpGet(url, retries)
	retries = retries or 2
	local lastErr = "HTTP gagal"

	for attempt = 1, retries do
		local ok, body = pcall(function()
			return game:HttpGet(url)
		end)
		if ok and type(body) == "string" and #body > 10 then
			local head = string.sub(body, 1, 32):lower()
			if not head:find("404: not found", 1, true) and not head:find("<!doctype html", 1, true) then
				return true, body
			end
			lastErr = "HTTP 404/HTML"
		else
			lastErr = tostring(body or "HttpGet error")
		end

		local reqFn = request or http_request or (syn and syn.request) or (http and http.request)
		if type(reqFn) == "function" then
			local reqOk, res = pcall(reqFn, {
				Url = url,
				Method = "GET",
			})
			if reqOk and type(res) == "table" and type(res.Body) == "string" and #res.Body > 10 then
				local status = tonumber(res.StatusCode) or 200
				if status >= 200 and status < 300 then
					return true, res.Body
				end
				lastErr = "HTTP " .. tostring(status)
			end
		end

		if attempt < retries then
			task.wait(0.25)
		end
	end

	return false, lastErr
end

-- Safe local cache helpers
local function readCache(filename)
	if type(isfile) ~= "function" or type(readfile) ~= "function" then
		return nil
	end
	local path = CACHE_FOLDER .. "/" .. filename
	local ok, exists = pcall(isfile, path)
	if not ok or not exists then
		return nil
	end
	local readOk, content = pcall(readfile, path)
	if readOk and type(content) == "string" and #content > 100 then
		return content
	end
	return nil
end

local function writeCache(filename, content)
	if type(writefile) ~= "function" or type(content) ~= "string" or #content < 50 then
		return
	end
	pcall(function()
		if type(isfolder) == "function" and type(makefolder) == "function" then
			if not isfolder(CACHE_FOLDER) then
				makefolder(CACHE_FOLDER)
			end
		end
		writefile(CACHE_FOLDER .. "/" .. filename, content)
	end)
end

-- Load WindUI Open-Source Library (dengan fallback URL)
local WindUI = nil
do
	local lastErr = "Unknown error"
	for _, url in ipairs(WINDUI_URLS) do
		local ok, body = safeHttpGet(url, 2)
		if ok then
			local loadOk, lib = pcall(function()
				local fn, compileErr = loadstring(body)
				if not fn then
					error(compileErr or "loadstring gagal")
				end
				return fn()
			end)
			if loadOk and type(lib) == "table" then
				WindUI = lib
				break
			else
				lastErr = tostring(lib)
			end
		else
			lastErr = tostring(body)
		end
	end

	if not WindUI then
		warn("[SambungKata] WindUI gagal dimuat: " .. tostring(lastErr))
		return
	end
end

-- Kata inti KBBI baku terverifikasi (100% ada di kbbi_gold.txt, fallback jika offline)
local EMERGENCY_WORDS = {
	a = { "ada", "akan", "anak", "atas", "adat", "akal", "alam", "ambil", "angin", "anjing", "apel", "ayam", "air", "awan", "aktif", "abadi" },
	b = { "baru", "bisa", "buat", "baik", "bagi", "bawa", "beda", "beri", "bukan", "bulan", "benar", "besar" },
	c = { "cara", "coba", "cari", "cerita", "cukup", "calon", "cabang", "cahaya", "cepat", "cuaca", "cerdas" },
	d = { "dari", "dalam", "dapat", "darah", "dasar", "daya", "depan", "demi", "dekat", "desa", "dunia" },
	e = { "enak", "emas", "elang", "empat", "ekor", "efek", "edisi", "ekonomi", "ejaan", "elok", "energi" },
	f = { "fakta", "fisik", "fungsi", "faktor", "forum", "formal", "fokus", "foto", "fase", "figur", "filsafat" },
	g = { "guna", "guru", "gaya", "gerak", "gambar", "garis", "ganti", "gabung", "ganda", "gagal", "garam" },
	h = { "hal", "hari", "hasil", "hidup", "harga", "huruf", "hutan", "harap", "hakim", "halus", "hukum" },
	i = { "itu", "ini", "ikut", "ingin", "ingat", "ilmu", "iman", "indah", "izin", "ikat", "iklim" },
	j = { "juga", "jadi", "jalan", "jauh", "jenis", "jelas", "jumlah", "jawab", "jiwa", "jaga", "janji" },
	k = { "kali", "kata", "kita", "kerja", "karena", "kuat", "kunci", "kulit", "kalau", "kabar", "kamus", "kantor", "kantin", "kancil" },
	l = { "lalu", "lebih", "lain", "langkah", "lihat", "luar", "lagi", "lokasi", "lahir", "lemah", "langit" },
	m = { "maka", "masa", "mau", "milik", "mulai", "malam", "mata", "modal", "masuk", "masih", "makan" },
	n = { "nama", "negara", "nilai", "nyata", "napas", "nalar", "niat", "naik", "normal", "nada", "nasihat" },
	o = { "oleh", "orang", "obat", "objek", "operasi", "optimal", "otak", "olah", "omong", "opsi", "ombak" },
	p = { "pada", "para", "pagi", "punya", "pakai", "pikir", "pola", "peran", "pesan", "perlu", "praktik" },
	q = { "qari", "qariah", "qasar", "qiraah", "qiraat", "qudsi", "quran" },
	r = { "rasa", "rata", "rakyat", "ruang", "rencana", "riset", "risiko", "ramah", "rapi", "ramai", "rumah" },
	s = { "satu", "sudah", "sama", "semua", "sabar", "sistem", "situasi", "sisi", "sakit", "saran", "strategi" },
	t = { "tetapi", "tidak", "tahun", "tempat", "tugas", "tujuan", "teknik", "tanda", "tepat", "terus", "tanah" },
	u = { "untuk", "uang", "usaha", "utama", "urusan", "unit", "upaya", "ulang", "umum", "ungkap", "udara" },
	v = { "visi", "valid", "variasi", "versi", "verbal", "vital", "virtual", "vaksin", "vektor", "volume" },
	w = { "waktu", "wajib", "warga", "wilayah", "wajar", "warisan", "warna", "wanita", "wahana", "wacana" },
	x = { "xilofon", "xenia", "xenofobia", "xenolit", "xantena", "xantofil" },
	y = { "yang", "yaitu", "yakni", "yakin", "yayasan", "yudisial", "yatim", "yodium", "yaksa" },
	z = { "zakat", "zona", "zaman", "ziarah", "zalim", "zahid", "zabur", "zaitun" },
}

-- Kata kunci penolakan server: dipisah antara "sudah dipakai" vs "tidak valid"
local REJECT_USED_KEYWORDS = {
	"sudah dipakai",
	"sudah digunakan",
	"telah dipakai",
	"telah digunakan",
	"already used",
	"kata yang sama",
	"kata duplikat",
	"duplicate",
}

local REJECT_INVALID_KEYWORDS = {
	"tidak valid",
	"kata salah",
	"wrong",
	"invalid",
	"kata tidak",
	"tidak ditemukan",
	"tidak terdaftar",
	"bukan kata",
	"kata gagal",
	"salah kata",
	"tidak ada",
	"kata anda",
	"not found",
	"not in dictionary",
	"terlalu pendek",
	"too short",
	"harus diawali",
	"must start with",
	"tidak sesuai",
}

-- Stopwords yang TIDAK BOLEH dianggap prefix jika terikut di kalimat anchor UI
local ANCHOR_STOPWORDS = {
	HURUF = true, KATA = true, INI = true, ITU = true, YANG = true,
	ADALAH = true, DENGAN = true, WITH = true, LETTER = true, WORD = true,
	YOUR = true, TURN = true, MULAI = true, START = true, AWALAN = true,
	SAMBUNG = true, BERIKUT = true, SELANJUTNYA = true, DARI = true,
}

-- Daftar label UI lobby/HUD yang diabaikan oleh Method 3 & Method 4
local IGNORED_UI_WORDS = {
	PLAY = true, SHOP = true, MENU = true, SKIP = true, PASS = true, STOP = true,
	EXIT = true, CHAT = true, BACK = true, JOIN = true, HELP = true, INFO = true,
	HOME = true, MUTE = true, AUTO = true, WIN = true, LOSE = true, AFK = true,
	VIP = true, NEW = true, PRO = true, LOBBY = true, READY = true, START = true,
	CLOSE = true, NEXT = true, DONE = true, SEND = true, OK = true, YES = true,
	NO = true, BUY = true, SELL = true, GIFT = true, CODE = true, FREE = true,
	NEWS = true, VOTE = true, KICK = true, TEAM = true, SOLO = true, DUO = true,
	GAME = true, TIME = true, WAIT = true, GO = true, ROUND = true, SCORE = true,
	RANK = true, BEST = true, TOP = true, KILL = true, DEAD = true, LIVE = true,
	HOST = true, ROOM = true, HIDE = true, SHOW = true, SAVE = true, LOAD = true,
	EDIT = true, COPY = true, LOCK = true, OPEN = true, TIPS = true, RULE = true,
	RULES = true, STATS = true, SKIN = true, SKINS = true, STORE = true, TRADE = true,
	QUEST = true, DAILY = true, CLAIM = true, BONUS = true, LUCKY = true, SPIN = true,
	COINS = true, CASH = true, GEMS = true, GOLD = true, XP = true, LVL = true,
	LEVEL = true, MAX = true, MIN = true, ON = true, OFF = true, MAIN = true,
	MULAI = true, KELUAR = true, TOKO = true, SKOR = true, WAKTU = true, RONDE = true,
	KALAH = true, MENANG = true, SIAP = true, TUTUP = true, BUKA = true, KIRIM = true,
	HAPUS = true, RESET = true, ULANG = true, LANJUT = true, TUNGGU = true,
	FPS = true, MVP = true, PTS = true, HP = true, GG = true, EZ = true,
	SFX = true, BGM = true, HUD = true, PING = true, MS = true,
}

local IGNORED_SCREEN_GUI_PREFIXES = {
	"WindUI",
	"LynxGui",
	"Chat",
	"BubbleChat",
	"Freecam",
	"Topbar",
	"RobloxGui",
	"Backpack",
	"PlayerList",
}

local SINGLE_SUFFIX_OPTIONS = {
	"A", "B", "C", "D", "E", "F", "G", "H", "I", "J", "K", "L", "M",
	"N", "O", "P", "Q", "R", "S", "T", "U", "V", "W", "X", "Y", "Z",
}

local DOUBLE_SUFFIX_OPTIONS = {
	"AH", "UH", "KS", "IA", "IO", "OI", "IF", "NG", "NY", "KH", "SY", "AX", "EX", "IX", "OX", "UX",
}

local TRIPLE_SUFFIX_OPTIONS = {
	"EKS", "IKS", "OKS", "AKS", "OID", "ISM", "ION", "UNG", "ING", "ANG", "AWA", "AYA", "ITA", "IKA", "NYA",
}

local KEYCODE_MAP = {
	a = Enum.KeyCode.A, b = Enum.KeyCode.B, c = Enum.KeyCode.C, d = Enum.KeyCode.D,
	e = Enum.KeyCode.E, f = Enum.KeyCode.F, g = Enum.KeyCode.G, h = Enum.KeyCode.H,
	i = Enum.KeyCode.I, j = Enum.KeyCode.J, k = Enum.KeyCode.K, l = Enum.KeyCode.L,
	m = Enum.KeyCode.M, n = Enum.KeyCode.N, o = Enum.KeyCode.O, p = Enum.KeyCode.P,
	q = Enum.KeyCode.Q, r = Enum.KeyCode.R, s = Enum.KeyCode.S, t = Enum.KeyCode.T,
	u = Enum.KeyCode.U, v = Enum.KeyCode.V, w = Enum.KeyCode.W, x = Enum.KeyCode.X,
	y = Enum.KeyCode.Y, z = Enum.KeyCode.Z,
}

local SPEED_PRESETS = {
	["Slow (Santai)"] = { delay = 0.19, hold = 0.018 },
	["Natural (Rekomendasi)"] = { delay = 0.065, hold = 0.012 },
	["Fast (Cepat)"] = { delay = 0.025, hold = 0.010 },
	["Ultra (Sangat Cepat)"] = { delay = 0.012, hold = 0.008 },
	["Instant (Kilat)"] = { delay = 0.004, hold = 0.005 },
}

local STRATEGY_MODES = {
	"Balanced (KBBI Umum - Rekomendasi)",
	"Safe / Anti-Reject (Paling Aman)",
	"Killer / Trap Lawan (Agresif)",
	"Kata Panjang (Max Skor)",
	"Fast (Tercepat)",
}

local CHAIN_LENGTH_MODES = {
	"Auto (Ikuti Awalan 1-4 Huruf)",
	"Kunci 1 Huruf (Akhiran 1H)",
	"Kunci 2 Huruf (Akhiran 2H)",
	"Kunci 3 Huruf (Akhiran 3H)",
	"Kunci 4 Huruf (Akhiran 4H)",
}

local WATCHDOG_TIMEOUT = 14
local MAX_INDEX_PREFIX_LEN = 4

-- ============================================================================
-- STRUCTURED DATABASE & DEDICATED 1 / 2 / 3 / 4 CHAR PREFIX INDEXES
-- ============================================================================
local allWords = {}
local wordTier = {}            -- word -> 1 (KBBI Gold) | 2 (KBBI Extended)
local commonWordSet = {}       -- word -> true (kata KBBI populer sehari-hari)
local tidakBakuSet = {}        -- word -> true (kata tidak baku / redirect "Lihat ...")
local validKbbiWords = {}      -- word -> true (lolos validasi fonetik ketat)

-- Indeks terpisah eksplisit untuk awalan 1, 2, 3, dan 4 karakter!
local prefixIndexByLen = {
	[1] = {},
	[2] = {},
	[3] = {},
	[4] = {},
}
local prefixUnusedByLen = {
	[1] = {},
	[2] = {},
	[3] = {},
	[4] = {},
}
local goldUnusedByLen = {
	[1] = {},
	[2] = {},
	[3] = {},
	[4] = {},
}
local prefixCoverage = { 0, 0, 0, 0 }

-- State Permainan & Lock Sesi (ANTI-OVERLAP / ANTI-CORRUPTED TYPING!)
local usedWords = {}           -- kata yang sudah dipakai di match ini
local rejectedBlacklist = {}   -- kata yang ditolak server sebagai invalid (permanen sesi ini)
local usedCount = 0
local goldWordCount = 0
local extendedWordCount = 0
local commonWordCount = 0
local tidakBakuCount = 0

local isAlive = true
local dictLoaded = false
local isLoadingDict = false
local isTyping = false
local stopRequested = false
local activeSessionId = 0      -- Monotonic lock: hanya 1 coroutine ketik yang boleh aktif!
local typingStartTime = nil
local dictSourceSummary = "Memuat database KBBI..."

-- Pengaturan User
local autoDetectEnabled = true
local autoTypeEnabled = true
local autoRetryEnabled = true
local humanizeTyping = true
local useExtendedDict = true
local blockTidakBaku = true
local enableLookahead = true
local predictFallbackEnabled = false
local allowPrefixFallback = false -- DEFAULT FALSE: Jangan ubah panjang awalan otomatis!
local debugLogEnabled = false

local currentSpeedName = "Natural (Rekomendasi)"
local currentStrategy = "Balanced (KBBI Umum - Rekomendasi)"
local currentChainMode = "Auto (Ikuti Awalan 1-4 Huruf)"
local startDelayMs = 200
local maxRetries = 6

local filter1 = {}
local filter2 = {}
local filter3 = {}
local customSuffixes = {}

local lastDetectedPrefix = ""
local lastDetectMethod = "-"
local lastDetectTime = 0
local lastTypedWord = nil
local lastTurnSucceeded = false
local lastSearchBestWord = nil
local lastSearchPrefix = nil
local typedCharCount = 0

local totalScore = 0
local successCount = 0
local rejectedCount = 0

-- UI References
local statusUI = {
	paragStatus = nil,
	paragDetect = nil,
	paragWords = nil,
	paragStats = nil,
	paragDictInfo = nil,
	paragTestResult = nil,
}

-- Logging & Safe UI helpers
local function debugLog(msg)
	if debugLogEnabled then
		print("[SambungKata] " .. tostring(msg))
	end
end

local function safeSetDesc(paragraph, text)
	if not isAlive or not paragraph then
		return
	end
	pcall(function()
		paragraph:SetDesc(tostring(text))
	end)
end

local function notify(title, content, duration, icon)
	if not isAlive or not WindUI then
		return
	end
	pcall(function()
		WindUI:Notify({
			Title = title or "Sambung Kata",
			Content = tostring(content or ""),
			Duration = duration or 3,
			Icon = icon or "sparkles",
		})
	end)
end

local function formatNumber(num)
	local str = tostring(math.floor(tonumber(num) or 0))
	local rem = #str % 3
	if rem == 0 then
		rem = 3
	end
	local result = string.sub(str, 1, rem)
	for i = rem + 1, #str, 3 do
		result = result .. "." .. string.sub(str, i, i + 2)
	end
	return result
end

-- Normalisasi string ketat (lowercase, trim spasi, ASCII a-z)
local function normalizeAlpha(str)
	if type(str) ~= "string" then
		return ""
	end
	local trimmed = str:match("^%s*(.-)%s*$") or ""
	return trimmed:lower()
end

-- Pencocokan prefix TEPAT di posisi 1 (case-insensitive, BUKAN substring!)
local function startsWithExact(word, prefix)
	if type(word) ~= "string" or type(prefix) ~= "string" then
		return false
	end
	local pLen = #prefix
	if pLen == 0 or #word < pLen then
		return false
	end
	return string.sub(word:lower(), 1, pLen) == prefix:lower()
end

local function getSuffix(word, len)
	return #word < len and word or string.sub(word, -len)
end

local function isVowel(ch)
	return ch == "a" or ch == "i" or ch == "u" or ch == "e" or ch == "o"
end

-- Filter fonetik bahasa Indonesia ketat (tolak noise OCR seperti aabi, aabinomin, aaui, konsonan beruntun)
local function isPhoneticallyClean(word)
	if type(word) ~= "string" then
		return false
	end
	local len = #word
	if len < 2 or len > 24 then
		return false
	end
	if not word:match("^[a-z]+$") then
		return false
	end
	-- Tolak kata tanpa vokal
	if not word:match("[aiueo]") then
		return false
	end
	-- Tolak 3 huruf identik beruntun (aaa, bbb, dll)
	for i = 1, len - 2 do
		local c = string.sub(word, i, i)
		if c == string.sub(word, i + 1, i + 1) and c == string.sub(word, i + 2, i + 2) then
			return false
		end
	end
	-- Tolak 5 konsonan beruntun atau 4 vokal beruntun
	if word:match("[bcdfghjklmnpqrstvwxyz][bcdfghjklmnpqrstvwxyz][bcdfghjklmnpqrstvwxyz][bcdfghjklmnpqrstvwxyz][bcdfghjklmnpqrstvwxyz]") then
		return false
	end
	if word:match("[aiueo][aiueo][aiueo][aiueo]") then
		return false
	end
	-- Tolak noise OCR khas kamus mentah ("aa..." seperti aabi, aabinomin, aaji, aal, aan)
	if len >= 3 and string.sub(word, 1, 2) == "aa" then
		return false
	end
	-- Tolak rasio vokal terlalu rendah pada kata panjang
	local vowelCount = 0
	for i = 1, len do
		if isVowel(string.sub(word, i, i)) then
			vowelCount = vowelCount + 1
		end
	end
	if len >= 4 and (vowelCount / len) < 0.20 then
		return false
	end
	return true
end

local function hasActiveFilter()
	for _, active in pairs(filter1) do
		if active then
			return true
		end
	end
	for _, active in pairs(filter2) do
		if active then
			return true
		end
	end
	for _, active in pairs(filter3) do
		if active then
			return true
		end
	end
	return #customSuffixes > 0
end

local function matchesSuffixFilter(word)
	local len = #word
	if #customSuffixes > 0 then
		for _, suf in ipairs(customSuffixes) do
			if len >= #suf and string.sub(word, -#suf) == suf then
				return true
			end
		end
	end
	if len >= 3 and filter3[string.sub(word, -3)] then
		return true
	end
	if len >= 2 and filter2[string.sub(word, -2)] then
		return true
	end
	if len >= 1 and filter1[string.sub(word, -1)] then
		return true
	end
	return false
end

local function resolveTargetChainLen(prefixLen)
	if currentChainMode == "Kunci 1 Huruf (Akhiran 1H)" then
		return 1
	elseif currentChainMode == "Kunci 2 Huruf (Akhiran 2H)" then
		return 2
	elseif currentChainMode == "Kunci 3 Huruf (Akhiran 3H)" then
		return 3
	elseif currentChainMode == "Kunci 4 Huruf (Akhiran 4H)" then
		return 4
	end
	return math.clamp(tonumber(prefixLen) or 2, 1, 4)
end

-- Real-time O(1) prefix counter update untuk indeks 1, 2, 3, dan 4 huruf
local function adjustPrefixCounters(word, delta)
	local tier = wordTier[word]
	if not tier then
		return
	end
	local maxLen = math.min(MAX_INDEX_PREFIX_LEN, #word)
	for len = 1, maxLen do
		local p = string.sub(word, 1, len)
		local uMap = prefixUnusedByLen[len]
		if uMap[p] then
			uMap[p] = math.max(0, uMap[p] + delta)
		end
		if tier == 1 then
			local gMap = goldUnusedByLen[len]
			if gMap[p] then
				gMap[p] = math.max(0, gMap[p] + delta)
			end
		end
	end
end

local function markWordUsed(word)
	local w = normalizeAlpha(word)
	if w == "" then
		return
	end
	if not usedWords[w] then
		usedWords[w] = true
		usedCount = usedCount + 1
		if not rejectedBlacklist[w] then
			adjustPrefixCounters(w, -1)
		end
	end
end

local function markWordBlacklisted(word)
	local w = normalizeAlpha(word)
	if w == "" then
		return
	end
	if not rejectedBlacklist[w] then
		rejectedBlacklist[w] = true
		if not usedWords[w] then
			adjustPrefixCounters(w, -1)
		end
	end
end

local function rebuildUnusedCounters()
	for len = 1, MAX_INDEX_PREFIX_LEN do
		prefixUnusedByLen[len] = {}
		goldUnusedByLen[len] = {}
		for p, list in pairs(prefixIndexByLen[len]) do
			local totalAvail = 0
			local goldAvail = 0
			for _, w in ipairs(list) do
				if not usedWords[w] and not rejectedBlacklist[w] then
					totalAvail = totalAvail + 1
					if wordTier[w] == 1 then
						goldAvail = goldAvail + 1
					end
				end
			end
			prefixUnusedByLen[len][p] = totalAvail
			goldUnusedByLen[len][p] = goldAvail
		end
	end
end

-- Ambil bucket mentah dari indeks 1H / 2H / 3H / 4H secara tepat (TANPA fallback ubah panjang!)
local function getBucketByPrefix(prefix)
	local p = normalizeAlpha(prefix)
	local pLen = #p
	if pLen == 0 or not p:match("^[a-z]+$") then
		return {}
	end
	if pLen <= MAX_INDEX_PREFIX_LEN then
		return prefixIndexByLen[pLen][p] or {}
	end
	-- Untuk prefix >= 5 huruf, saring ketat dari bucket 4 huruf
	local base = prefixIndexByLen[4][string.sub(p, 1, 4)]
	if not base then
		return {}
	end
	local narrowed = {}
	for _, w in ipairs(base) do
		if startsWithExact(w, p) then
			narrowed[#narrowed + 1] = w
		end
	end
	return narrowed
end

local function hasPrefixInDatabase(prefix)
	local p = normalizeAlpha(prefix)
	local pLen = #p
	if pLen == 0 or not p:match("^[a-z]+$") then
		return false
	end
	if pLen <= MAX_INDEX_PREFIX_LEN then
		local b = prefixIndexByLen[pLen][p]
		return b ~= nil and #b > 0
	end
	return #getBucketByPrefix(p) > 0
end

local function countOptionsForPrefix(prefix)
	local p = normalizeAlpha(prefix)
	local pLen = #p
	if pLen == 0 or not p:match("^[a-z]+$") then
		return 0
	end
	if pLen <= MAX_INDEX_PREFIX_LEN then
		return goldUnusedByLen[pLen][p] or prefixUnusedByLen[pLen][p] or 0
	end
	local bucket = getBucketByPrefix(p)
	local cnt = 0
	for _, w in ipairs(bucket) do
		if not usedWords[w] and not rejectedBlacklist[w] then
			cnt = cnt + 1
		end
	end
	return cnt
end

local function getDifficultyLabel(count)
	if count == 0 then
		return "SKAKMAT (0 opsi!)"
	elseif count <= 4 then
		return "Sangat Susah"
	elseif count <= 15 then
		return "Susah"
	elseif count <= 45 then
		return "Sedang"
	else
		return "Mudah"
	end
end

-- ============================================================================
-- VALIDATION GATE KETAT (DATABASE FIRST, VALIDATION FIRST, SELECTION SECOND!)
-- ============================================================================
-- Mengembalikan: ("VALID", "OK") atau ("REJECTED", reasonCode)
local function validateCandidate(word, prefix, opts)
	opts = opts or {}
	local w = normalizeAlpha(word)
	local p = normalizeAlpha(prefix)

	if #p == 0 or not p:match("^[a-z]+$") then
		return "REJECTED", "INVALID_PREFIX"
	end
	if #w < 2 or not w:match("^[a-z]+$") then
		return "REJECTED", "INVALID_WORD_FORMAT"
	end
	-- GATE 1: WAJIB ADA DI DATABASE KBBI (AI dilarang keras mengarang kata!)
	if not wordTier[w] then
		return "REJECTED", "NOT_IN_DATABASE"
	end
	-- GATE 2: TOLAK KATA TIDAK BAKU / REDIRECT (kecuali dimatikan eksplisit)
	if (opts.allowTidakBaku ~= true) and blockTidakBaku and tidakBakuSet[w] then
		return "REJECTED", "TIDAK_BAKU"
	end
	-- GATE 3: PREFIX WAJIB COCOK TEPAT DI POSISI PERTAMA (case-insensitive)
	if not startsWithExact(w, p) then
		return "REJECTED", "WRONG_PREFIX"
	end
	-- GATE 4: PANJANG KATA (default >= #prefix; saat requireLonger=true harus > #prefix)
	if opts.requireLonger == true and #w <= #p then
		return "REJECTED", "TOO_SHORT_FOR_PREFIX"
	end
	-- GATE 5: CEK RIWAYAT TERPAKAI & BLACKLIST
	if opts.checkUsed ~= false and usedWords[w] then
		return "REJECTED", "ALREADY_USED"
	end
	if opts.checkBlacklist ~= false and rejectedBlacklist[w] then
		return "REJECTED", "BLACKLISTED"
	end
	if opts.tempSkip and opts.tempSkip[w] then
		return "REJECTED", "SKIPPED_THIS_TURN"
	end
	-- GATE 6: KUALITAS FONETIK (tolak noise)
	if opts.allowSuspicious ~= true and not validKbbiWords[w] then
		return "REJECTED", "FAILED_PHONETIC_CHECK"
	end

	return "VALID", "OK"
end

-- Build 4 dedicated prefix indexes (1H, 2H, 3H, 4H) secara non-blocking
local function buildIndex()
	for len = 1, MAX_INDEX_PREFIX_LEN do
		prefixIndexByLen[len] = {}
		prefixUnusedByLen[len] = {}
		goldUnusedByLen[len] = {}
	end
	validKbbiWords = {}
	prefixCoverage = { 0, 0, 0, 0 }

	local function indexPass(filterFn)
		local processed = 0
		for _, word in ipairs(allWords) do
			if filterFn(word) then
				if isPhoneticallyClean(word) then
					validKbbiWords[word] = true
				end
				local tier = wordTier[word] or 2
				local maxLen = math.min(MAX_INDEX_PREFIX_LEN, #word)
				local isAvail = (not usedWords[word]) and (not rejectedBlacklist[word])
				for len = 1, maxLen do
					local p = string.sub(word, 1, len)
					local idxMap = prefixIndexByLen[len]
					local bucket = idxMap[p]
					if not bucket then
						bucket = {}
						idxMap[p] = bucket
						prefixUnusedByLen[len][p] = 0
						goldUnusedByLen[len][p] = 0
						prefixCoverage[len] = prefixCoverage[len] + 1
					end
					bucket[#bucket + 1] = word
					if isAvail then
						prefixUnusedByLen[len][p] = prefixUnusedByLen[len][p] + 1
						if tier == 1 then
							goldUnusedByLen[len][p] = goldUnusedByLen[len][p] + 1
						end
					end
				end
				processed = processed + 1
				if processed % 15000 == 0 then
					task.wait()
				end
			end
		end
	end

	-- Urutan bucket: Pass 1 = Gold+Common (paling alami), Pass 2 = Gold, Pass 3 = Extended
	indexPass(function(w)
		return wordTier[w] == 1 and commonWordSet[w] == true
	end)
	indexPass(function(w)
		return wordTier[w] == 1 and not commonWordSet[w]
	end)
	indexPass(function(w)
		return wordTier[w] == 2
	end)
end

-- Filter kandidat menggunakan indeks prefix eksak + validation gate
local function getValidatedCandidates(prefix, opts)
	opts = opts or {}
	local p = normalizeAlpha(prefix)
	local bucket = getBucketByPrefix(p)
	if #bucket == 0 then
		return {}
	end

	local maxTier = opts.maxTier or (useExtendedDict and 2 or 1)
	local useFilter = (not opts.ignoreFilter) and hasActiveFilter()
	local matched = {}

	for _, word in ipairs(bucket) do
		local tier = wordTier[word] or 2
		if tier <= maxTier then
			local status = validateCandidate(word, p, opts)
			if status == "VALID" then
				if (not useFilter) or matchesSuffixFilter(word) then
					matched[#matched + 1] = word
				end
			end
		end
	end

	return matched
end

-- Evaluasi bobot trap terkalibrasi khusus untuk 1 Huruf vs 2/3/4 Huruf
local function evalTrapBonus(optsCount, scale, chainLen)
	if chainLen == 1 then
		if optsCount == 0 then
			return 220 * scale
		elseif optsCount <= 35 then
			return 165 * scale -- Q, X
		elseif optsCount <= 140 then
			return 120 * scale -- Z, Y
		elseif optsCount <= 350 then
			return 80 * scale  -- V, W
		elseif optsCount <= 700 then
			return 42 * scale  -- F, U, O, E, N
		elseif optsCount > 2500 then
			return -28 * scale -- Hindari huruf terlalu umum
		end
		return 0
	end

	if optsCount == 0 then
		return 240 * scale
	elseif optsCount <= 2 then
		return 160 * scale
	elseif optsCount <= 5 then
		return 110 * scale
	elseif optsCount <= 12 then
		return 68 * scale
	elseif optsCount <= 30 then
		return 32 * scale
	elseif optsCount <= 80 then
		return 10 * scale
	elseif optsCount > 1500 then
		return -14 * scale
	end
	return 0
end

-- 2-Ply Mini-Lookahead: cek jika 1..5 kemungkinan balasan lawan justru aman bagi kita
local function evalTwoPlySafety(targetSuffix, targetLen)
	if not enableLookahead or #targetSuffix == 0 then
		return 0
	end
	local bucket = getBucketByPrefix(targetSuffix)
	if #bucket == 0 then
		return 35
	end
	local checked = 0
	local safeReplies = 0
	local dangerousReplies = 0
	for _, oppWord in ipairs(bucket) do
		if #oppWord > #targetSuffix and not usedWords[oppWord] and not rejectedBlacklist[oppWord] then
			checked = checked + 1
			local ourNextPrefix = getSuffix(oppWord, targetLen)
			local ourOpts = countOptionsForPrefix(ourNextPrefix)
			if ourOpts >= 15 then
				safeReplies = safeReplies + 1
			elseif ourOpts <= 2 then
				dangerousReplies = dangerousReplies + 1
			end
			if checked >= 6 then
				break
			end
		end
	end
	if checked == 0 then
		return 35
	end
	return (safeReplies * 7) - (dangerousReplies * 14)
end

-- Mesin Penilaian Kata: Prioritaskan KBBI Alami & Umum di Balanced/Safe, Trap Agresif di Killer
local function scoreWord(word, strategy, prefixLen)
	strategy = strategy or currentStrategy
	local targetLen = resolveTargetChainLen(prefixLen)
	local score = 0
	local len = #word
	local tier = wordTier[word] or 2
	local isCommon = commonWordSet[word] == true
	local isValid = validKbbiWords[word] == true

	if tier == 1 then
		score = score + 75
	else
		score = score + 15
	end
	if isValid then
		score = score + 25
	end
	if tidakBakuSet[word] then
		score = score - 300
	end

	local primarySuffix = getSuffix(word, targetLen):lower()
	local primaryOpts = countOptionsForPrefix(primarySuffix)
	local secLen = targetLen == 1 and 2 or (targetLen - 1)
	local secSuffix = getSuffix(word, secLen):lower()
	local secOpts = countOptionsForPrefix(secSuffix)

	if strategy == "Safe / Anti-Reject (Paling Aman)" then
		if isCommon then
			score = score + 220
		end
		if len >= 4 and len <= 8 then
			score = score + 55
		elseif len >= 3 and len <= 10 then
			score = score + 30
		elseif len >= 12 then
			score = score - 25
		end
		if not word:match("[qwxz]") then
			score = score + 25
		end
		score = score + evalTrapBonus(primaryOpts, 0.20, targetLen)
		return score
	end

	if strategy == "Kata Panjang (Max Skor)" then
		if isCommon then
			score = score + 95
		end
		if len >= 10 and len <= 18 then
			score = score + len * 14
		elseif len > 18 then
			score = score + 240 + (len - 18) * 5
		else
			score = score + len * 6
		end
		score = score + evalTrapBonus(primaryOpts, 0.40, targetLen)
		return score
	end

	if strategy == "Killer / Trap Lawan (Agresif)" then
		if isCommon then
			score = score + 45
		end
		local secWeight = (targetLen == 1) and 0.12 or 0.30
		score = score + evalTrapBonus(primaryOpts, 1.35, targetLen)
		score = score + evalTrapBonus(secOpts, secWeight, secLen)
		if primaryOpts >= 1 and primaryOpts <= 5 then
			score = score + evalTwoPlySafety(primarySuffix, targetLen)
		end
		if len >= 5 and len <= 10 then
			score = score + 14
		end
		return score
	end

	-- Default: Balanced (KBBI Umum - Rekomendasi)
	-- Prioritaskan kata KBBI populer sehari-hari (+175) agar TIDAK memilih jargon asing/aneh,
	-- lalu pilih akhiran terbaik DI ANTARA kata KBBI yang bersih & alami!
	if isCommon then
		score = score + 175
	end
	if len >= 4 and len <= 9 then
		score = score + 32
	elseif len >= 10 and len <= 12 then
		score = score + 18
	elseif len >= 3 and len < 4 then
		score = score + 14
	elseif len >= 13 then
		score = score + 4
	else
		score = score - 15
	end

	local secWeight = (targetLen == 1) and 0.10 or 0.22
	score = score + evalTrapBonus(primaryOpts, 0.65, targetLen)
	score = score + evalTrapBonus(secOpts, secWeight, secLen)
	if primaryOpts >= 1 and primaryOpts <= 4 then
		score = score + evalTwoPlySafety(primarySuffix, targetLen)
	end

	return score
end

-- Pilih kandidat terbaik dari daftar yang SUDAH LOLOS VALIDASI (Selection Second!)
local function pickBestFromValidated(candidates, strategy, prefixLen)
	local total = #candidates
	if total == 0 then
		return nil, 0
	end

	strategy = strategy or currentStrategy
	if strategy == "Fast (Tercepat)" then
		local pool = {}
		local lim = math.min(total, 40)
		for i = 1, lim do
			local w = candidates[i]
			if wordTier[w] == 1 and validKbbiWords[w] then
				pool[#pool + 1] = w
				if #pool >= 10 then
					break
				end
			end
		end
		local chosen = #pool > 0 and pool[math.random(1, #pool)] or candidates[1]
		return chosen, scoreWord(chosen, strategy, prefixLen)
	end

	local maxEval = 500
	local bestWords = {}
	local bestScore = -math.huge

	local function evaluate(w)
		local s = scoreWord(w, strategy, prefixLen)
		if s > bestScore then
			bestScore = s
			bestWords = { w }
		elseif s == bestScore and #bestWords < 6 then
			bestWords[#bestWords + 1] = w
		end
	end

	if total <= maxEval then
		for i = 1, total do
			evaluate(candidates[i])
		end
	else
		-- Selalu ikutkan 200 kandidat teratas (Gold+Common!) + 300 stratified tersebar di seluruh bucket
		local headCount = math.min(200, total)
		for i = 1, headCount do
			evaluate(candidates[i])
		end
		local rem = total - headCount
		local tailEval = maxEval - headCount
		local step = rem / tailEval
		local offset = math.random() * step
		for k = 0, tailEval - 1 do
			local idx = math.min(total, math.floor(headCount + 1 + offset + k * step))
			evaluate(candidates[idx])
		end
	end

	if #bestWords == 0 then
		return candidates[1], 0
	end
	local picked = bestWords[math.random(1, #bestWords)]
	return picked, bestScore
end

-- ============================================================================
-- FUNGSI INTI PEMILIHAN KATA (STRICT PREFIX, NO FABRICATION, RETURNS STRUCT)
-- ============================================================================
-- Return: { status = "OK" | "NO_VALID_CANDIDATE", word = string|nil, prefix = string, level = number, score = number, reason = string }
local function selectWordForPrefix(prefix, opts)
	opts = opts or {}
	local p = normalizeAlpha(prefix)
	if #p == 0 or not p:match("^[a-z]+$") then
		return {
			status = "NO_VALID_CANDIDATE",
			word = nil,
			prefix = p,
			level = 0,
			score = 0,
			reason = "INVALID_PREFIX",
		}
	end

	local pLen = #p
	local hasFilter = (opts.ignoreFilter ~= true) and hasActiveFilter()
	local tempSkip = opts.tempSkip or {}
	local requireLonger = opts.requireLonger == true
	local allowExactFallback = opts.allowExactFallback ~= false

	local function trySearch(requireLong)
		-- Level 1: KBBI Gold (Tier 1) + Filter Akhiran aktif + Anti Tidak-Baku
		local c1 = getValidatedCandidates(p, {
			maxTier = 1,
			ignoreFilter = opts.ignoreFilter == true,
			allowSuspicious = false,
			allowTidakBaku = false,
			requireLonger = requireLong,
			tempSkip = tempSkip,
		})
		if #c1 > 0 then
			local w, sc = pickBestFromValidated(c1, opts.strategy or currentStrategy, pLen)
			return w, 1, sc
		end

		-- Level 2: KBBI Gold (Tier 1), relaksasi filter akhiran (jika filter aktif)
		if hasFilter then
			local c2 = getValidatedCandidates(p, {
				maxTier = 1,
				ignoreFilter = true,
				allowSuspicious = false,
				allowTidakBaku = false,
				requireLonger = requireLong,
				tempSkip = tempSkip,
			})
			if #c2 > 0 then
				local w, sc = pickBestFromValidated(c2, opts.strategy or currentStrategy, pLen)
				return w, 2, sc
			end
		end

		-- Level 3: Perluas ke KBBI Extended (Tier 2) jika aktif (tetap strict prefix + anti tidak baku!)
		if useExtendedDict then
			local c3 = getValidatedCandidates(p, {
				maxTier = 2,
				ignoreFilter = opts.ignoreFilter == true,
				allowSuspicious = false,
				allowTidakBaku = false,
				requireLonger = requireLong,
				tempSkip = tempSkip,
			})
			if #c3 == 0 and hasFilter then
				c3 = getValidatedCandidates(p, {
					maxTier = 2,
					ignoreFilter = true,
					allowSuspicious = false,
					allowTidakBaku = false,
					requireLonger = requireLong,
					tempSkip = tempSkip,
				})
			end
			if #c3 > 0 then
				local w, sc = pickBestFromValidated(c3, opts.strategy or currentStrategy, pLen)
				return w, 3, sc
			end
		end

		-- Level 4: Auto-reset riwayat usedWords khusus prefix EKSAK ini saja (JANGAN hapus blacklist, JANGAN ubah prefix!)
		if opts.allowUsedReset ~= false then
			local bucket = getBucketByPrefix(p)
			local resetCnt = 0
			for _, w in ipairs(bucket) do
				if usedWords[w] and not rejectedBlacklist[w] and (not requireLong or #w > pLen) then
					usedWords[w] = nil
					usedCount = math.max(0, usedCount - 1)
					adjustPrefixCounters(w, 1)
					resetCnt = resetCnt + 1
				end
			end
			if resetCnt > 0 then
				safeSetDesc(statusUI.paragStatus, "Auto-reset " .. resetCnt .. " kata terpakai untuk prefix: " .. p:upper())
				local c4 = getValidatedCandidates(p, {
					maxTier = useExtendedDict and 2 or 1,
					ignoreFilter = true,
					allowSuspicious = false,
					allowTidakBaku = false,
					requireLonger = requireLong,
					tempSkip = tempSkip,
				})
				if #c4 > 0 then
					local w, sc = pickBestFromValidated(c4, opts.strategy or currentStrategy, pLen)
					return w, 4, sc
				end
			end
		end

		return nil, 0, 0
	end

	-- 1. Coba cari kata yang memperpanjang prefix (jika requireLonger=true)
	local chosen, lvl, sc = trySearch(requireLonger)

	-- 2. Jika tidak ada kata lebih panjang, tetapi kata yang SAMA PERSIS dengan prefix valid di KBBI (mis. "AKAN" -> "akan")
	if not chosen and requireLonger and allowExactFallback then
		chosen, lvl, sc = trySearch(false)
	end

	-- FINAL VALIDATION GATE sebelum mengembalikan hasil!
	if chosen then
		local vStatus, vReason = validateCandidate(chosen, p, {
			allowTidakBaku = false,
			allowSuspicious = false,
			requireLonger = false,
			tempSkip = tempSkip,
		})
		if vStatus == "VALID" then
			return {
				status = "OK",
				word = chosen,
				prefix = p,
				level = lvl,
				score = sc,
				reason = "OK",
			}
		else
			debugLog("Final gate blocked candidate '" .. tostring(chosen) .. "': " .. tostring(vReason))
		end
	end

	-- TIDAK ADA KANDIDAT VALID -> JANGAN PERNAH MENGARANG KATA ATAU UBAH PANJANG AWALAN!
	return {
		status = "NO_VALID_CANDIDATE",
		word = nil,
		prefix = p,
		level = 0,
		score = 0,
		reason = "NO_VALID_CANDIDATE",
	}
end

-- ============================================================================
-- VIRTUAL KEYBOARD HELPERS (TERKUNCI SESSION ID - ANTI RACE CONDITION!)
-- ============================================================================
local function getTypingTimings()
	local preset = SPEED_PRESETS[currentSpeedName] or SPEED_PRESETS["Natural (Rekomendasi)"]
	local delay = preset.delay
	local hold = preset.hold
	if humanizeTyping and delay >= 0.015 then
		delay = delay * (0.75 + math.random() * 0.5)
		hold = hold * (0.8 + math.random() * 0.45)
	end
	return delay, hold
end

local function isSessionActive(sessionId)
	return isAlive and (not stopRequested) and (sessionId == activeSessionId)
end

local function pressChar(ch, sessionId)
	if sessionId and not isSessionActive(sessionId) then
		return false
	end
	local keyCode = KEYCODE_MAP[ch:lower()]
	if not keyCode then
		return false
	end
	local _, hold = getTypingTimings()
	local ok = pcall(function()
		VirtualInputManager:SendKeyEvent(true, keyCode, false, game)
		task.wait(hold)
		VirtualInputManager:SendKeyEvent(false, keyCode, false, game)
	end)
	return ok
end

local function pressBackspaces(count, sessionId)
	if count <= 0 then
		return
	end
	for _ = 1, count do
		if not isAlive then
			break
		end
		if sessionId and sessionId ~= activeSessionId then
			break
		end
		pcall(function()
			VirtualInputManager:SendKeyEvent(true, Enum.KeyCode.Backspace, false, game)
			task.wait(0.012)
			VirtualInputManager:SendKeyEvent(false, Enum.KeyCode.Backspace, false, game)
		end)
		task.wait(0.014)
	end
	task.wait(0.06)
end

local function pressEnter(sessionId)
	if sessionId and not isSessionActive(sessionId) then
		return
	end
	pcall(function()
		VirtualInputManager:SendKeyEvent(true, Enum.KeyCode.Return, false, game)
		task.wait(0.012)
		VirtualInputManager:SendKeyEvent(false, Enum.KeyCode.Return, false, game)
	end)
end

-- HARD-GUARDED typeWord: TIDAK AKAN PERNAH mengetik jika gagal validasi prefix/database!
local function typeWordStrict(word, prefix, sessionId)
	local wLower = normalizeAlpha(word)
	local pLower = normalizeAlpha(prefix)

	-- DOUBLE VALIDATION GATE TEPAT SEBELUM MENGETIK!
	local vStatus, vReason = validateCandidate(wLower, pLower, {
		checkUsed = false,
		checkBlacklist = false,
		allowTidakBaku = false,
		allowSuspicious = false,
		requireLonger = false,
	})
	if vStatus ~= "VALID" then
		debugLog("BLOCKED BEFORE TYPING (" .. tostring(vReason) .. "): word=" .. wLower .. " prefix=" .. pLower)
		return -1, "", vReason
	end

	-- Karena startsWithExact sudah dijamin TRUE, sisa huruf PASTI string.sub(wLower, #pLower + 1)
	local remainder = string.sub(wLower, #pLower + 1)
	if #remainder == 0 then
		-- Kasus valid exact match (mis. prefix "akan" -> kata "akan", tinggal tekan Enter)
		return 0, "", "EXACT_MATCH"
	end

	local count = 0
	for i = 1, #remainder do
		if not isSessionActive(sessionId) then
			return count, remainder, "ABORTED"
		end
		local ch = string.sub(remainder, i, i)
		if pressChar(ch, sessionId) then
			count = count + 1
		end
		local delay = getTypingTimings()
		task.wait(delay)
	end
	return count, remainder, "OK"
end

-- ============================================================================
-- GUI SCANNER HELPERS (ANTI-RICHTEXT, ANTI-STOPWORD, ANTI-FALSE-POSITIVE)
-- ============================================================================
local function shouldIgnoreScreenGui(gui)
	if not gui or not gui:IsA("ScreenGui") then
		return true
	end
	if gui.Enabled == false then
		return true
	end
	local name = gui.Name or ""
	for _, prefix in ipairs(IGNORED_SCREEN_GUI_PREFIXES) do
		if startsWithExact(name, prefix) then
			return true
		end
	end
	return false
end

local function isGuiVisible(obj)
	local current = obj
	while current do
		if current:IsA("GuiObject") then
			if current.Visible == false then
				return false
			end
		elseif current:IsA("ScreenGui") then
			return current.Enabled ~= false
		end
		current = current.Parent
	end
	return true
end

local function getCleanText(obj)
	local ok, txt = pcall(function()
		local ct = obj.ContentText
		if type(ct) == "string" and #ct > 0 then
			return ct
		end
		return obj.Text
	end)
	if not ok or type(txt) ~= "string" then
		return ""
	end
	txt = txt:gsub("<[^>]+>", "")
	txt = txt:match("^%s*(.-)%s*$") or ""
	return txt
end

local function getTextObjects(root)
	local results = {}
	local ok, descendants = pcall(function()
		return root:GetDescendants()
	end)
	if not ok or type(descendants) ~= "table" then
		return results
	end
	for _, obj in ipairs(descendants) do
		-- JANGAN baca TextBox (kotak ketikan pemain!) sebagai label awalan
		if obj:IsA("TextLabel") or obj:IsA("TextButton") then
			results[#results + 1] = obj
		end
	end
	return results
end

local function detectRejectionPopup()
	for _, gui in ipairs(PlayerGui:GetChildren()) do
		if not shouldIgnoreScreenGui(gui) then
			for _, obj in ipairs(getTextObjects(gui)) do
				if isGuiVisible(obj) then
					local clean = getCleanText(obj)
					if #clean >= 4 then
						local lowerText = clean:lower()
						for _, kw in ipairs(REJECT_USED_KEYWORDS) do
							if lowerText:find(kw, 1, true) then
								return true, "used", clean
							end
						end
						for _, kw in ipairs(REJECT_INVALID_KEYWORDS) do
							if lowerText:find(kw, 1, true) then
								return true, "invalid", clean
							end
						end
					end
				end
			end
		end
	end
	return false, nil, nil
end

local function scanOpponentWords(textObjs)
	for _, obj in ipairs(textObjs) do
		if isGuiVisible(obj) then
			local txt = getCleanText(obj)
			if #txt >= 6 and #txt <= 64 then
				local lowerTxt = txt:lower()
				local prevWord = lowerTxt:match("kata%s+sebelumnya%s*:?%s*([a-z]+)")
					or lowerTxt:match("kata%s+terakhir%s*:?%s*([a-z]+)")
					or lowerTxt:match("last%s+word%s*:?%s*([a-z]+)")
					or lowerTxt:match("sebelumnya%s*:%s*([a-z]+)")
				if prevWord and #prevWord >= 2 and wordTier[prevWord] and not usedWords[prevWord] then
					markWordUsed(prevWord)
					debugLog("Catat kata lawan: " .. prevWord:upper())
				end
			end
		end
	end
end

local function isValidPrefixCandidate(txt, strictMode)
	if type(txt) ~= "string" then
		return false
	end
	local len = #txt
	if len < 1 or len > 5 then
		return false
	end
	if not txt:match("^%a+$") then
		return false
	end
	local upper = txt:upper()
	if ANCHOR_STOPWORDS[upper] then
		return false
	end
	if strictMode and IGNORED_UI_WORDS[upper] then
		return false
	end
	return true
end

-- Deteksi awalan 1-4 (hingga 5) huruf secara presisi (tanpa jebakan anchor tail & tanpa baca kata ketikan)
local function detectCurrentPrefix()
	local detected = nil
	local methodUsed = nil

	for _, gui in ipairs(PlayerGui:GetChildren()) do
		if not shouldIgnoreScreenGui(gui) then
			local textObjs = getTextObjects(gui)
			scanOpponentWords(textObjs)
			local anchorObj = nil

			-- Method 1: Cari pola anchor eksplisit ("Hurufnya adalah: X", "Awalan: X", dll)
			for _, obj in ipairs(textObjs) do
				if isGuiVisible(obj) then
					local txt = getCleanText(obj)
					local lowerTxt = txt:lower()
					if lowerTxt:find("hurufnya%s+adalah")
						or lowerTxt:find("kata%s+dimulai%s+dengan")
						or lowerTxt:find("mulai%s+dengan")
						or lowerTxt:find("start%s+with")
					then
						anchorObj = obj
						local found = txt:match("[Hh]urufnya%s+adalah%s*:?%s*(%a+)")
							or txt:match("[Dd]imulai%s+dengan%s*:?%s*(%a+)")
							or txt:match("[Mm]ulai%s+dengan%s*:?%s*(%a+)")
							or txt:match("[Ss]tart%s+with%s*:?%s*(%a+)")
						if isValidPrefixCandidate(found, false) then
							detected = found:upper()
							methodUsed = "Method 1 (Anchor Inline)"
							break
						end
						break
					end
				end
			end

			-- Cek sibling & ancestor dari label anchor Method 1
			if anchorObj and not detected then
				local parent = anchorObj.Parent
				if parent then
					for _, child in ipairs(parent:GetChildren()) do
						if child ~= anchorObj and (child:IsA("TextLabel") or child:IsA("TextButton")) and isGuiVisible(child) then
							local txt = getCleanText(child)
							if isValidPrefixCandidate(txt, true) then
								detected = txt:upper()
								methodUsed = "Method 1 (Sibling)"
								break
							end
						end
					end
				end

				if not detected then
					local ancestor = anchorObj.Parent
					for _ = 1, 4 do
						if not ancestor or ancestor:IsA("ScreenGui") then
							break
						end
						ancestor = ancestor.Parent
						if ancestor then
							for _, desc in ipairs(ancestor:GetDescendants()) do
								if desc ~= anchorObj and (desc:IsA("TextLabel") or desc:IsA("TextButton")) and isGuiVisible(desc) then
									local txt = getCleanText(desc)
									if isValidPrefixCandidate(txt, true) then
										detected = txt:upper()
										methodUsed = "Method 1 (Ancestor)"
										break
									end
								end
							end
							if detected then
								break
							end
						end
					end
				end
			end

			-- Method 2: Cari "Huruf: XXX" / "Awalan: XXX" / "Letter: XXX"
			if not detected then
				for _, obj in ipairs(textObjs) do
					if isGuiVisible(obj) then
						local txt = getCleanText(obj)
						local found = txt:match("[Hh]uruf%s*:%s*(%a+)")
							or txt:match("[Hh]uruf%s+[Aa]wal%s*:?%s*(%a+)")
							or txt:match("[Aa]walan%s*:%s*(%a+)")
							or txt:match("[Ll]etter%s*:%s*(%a+)")
						if isValidPrefixCandidate(found, false) then
							detected = found:upper()
							methodUsed = "Method 2 (Label Prefix)"
							break
						end
					end
				end
			end

			-- Method 3: Cari di sekitar "waktu bermain"
			if not detected then
				for _, obj in ipairs(textObjs) do
					if isGuiVisible(obj) then
						local txtLower = getCleanText(obj):lower()
						if txtLower:find("waktu bermain", 1, true) then
							local ancestor = obj.Parent
							for _ = 1, 4 do
								if not ancestor or ancestor:IsA("ScreenGui") then
									break
								end
								ancestor = ancestor.Parent
								if ancestor then
									for _, desc in ipairs(ancestor:GetDescendants()) do
										if (desc:IsA("TextLabel") or desc:IsA("TextButton")) and isGuiVisible(desc) then
											local t = getCleanText(desc)
											local isBigText = (desc.TextSize and desc.TextSize >= 20)
												or (desc.TextScaled and desc.AbsoluteSize and desc.AbsoluteSize.Y >= 24)
											if isValidPrefixCandidate(t, true) and isBigText then
												detected = t:upper()
												methodUsed = "Method 3 (Waktu Bermain)"
												break
											end
										end
									end
									if detected then
										break
									end
								end
							end
							break
						end
					end
				end
			end

			-- Method 4: Fallback huruf kapital besar (WAJIB eksis di database prefix & bukan kata yang baru diketik!)
			if not detected then
				for _, obj in ipairs(textObjs) do
					if isGuiVisible(obj) then
						local txt = getCleanText(obj)
						if txt:match("^%u+$") and #txt >= 1 and #txt <= 4 and isValidPrefixCandidate(txt, true) then
							local isNotOwnTyped = (not lastTypedWord) or (txt:lower() ~= lastTypedWord:lower())
							local isLarge = (obj.TextSize and obj.TextSize >= 30)
								or (obj.TextScaled and obj.AbsoluteSize and obj.AbsoluteSize.Y >= 36)
							if isLarge and isNotOwnTyped and (not dictLoaded or hasPrefixInDatabase(txt)) then
								detected = txt
								methodUsed = "Method 4 (Large Caps Verified)"
								break
							end
						end
					end
				end
			end

			if detected then
				break
			end
		end
	end

	return detected, methodUsed
end

-- ============================================================================
-- MULTI-MIRROR ZERO-FAIL KBBI DATABASE LOADER (HARDENED SANITIZER)
-- ============================================================================
local function addWord(word, tier, requireClean)
	local w = normalizeAlpha(word)
	if #w < 2 or #w > 24 or not w:match("^[a-z]+$") then
		return false
	end
	if requireClean and not isPhoneticallyClean(w) then
		return false
	end

	local existingTier = wordTier[w]
	if not existingTier then
		wordTier[w] = tier
		allWords[#allWords + 1] = w
		if tier == 1 then
			goldWordCount = goldWordCount + 1
		else
			extendedWordCount = extendedWordCount + 1
		end
		return true
	elseif tier < existingTier then
		wordTier[w] = tier
		goldWordCount = goldWordCount + 1
		extendedWordCount = math.max(0, extendedWordCount - 1)
	end
	return false
end

local function ingestWordList(body, tier, requireClean, markAsCommon)
	local added = 0
	local lines = 0
	for line in body:gmatch("[^\r\n]+") do
		local w = normalizeAlpha(line)
		if addWord(w, tier, requireClean) then
			added = added + 1
		end
		if markAsCommon and wordTier[w] and not commonWordSet[w] then
			commonWordSet[w] = true
			commonWordCount = commonWordCount + 1
		end
		lines = lines + 1
		if lines % 25000 == 0 then
			task.wait()
		end
	end
	return added
end

local function ingestCommonList(body)
	local count = 0
	local lines = 0
	for line in body:gmatch("[^\r\n]+") do
		local w = normalizeAlpha(line)
		if wordTier[w] and not commonWordSet[w] then
			commonWordSet[w] = true
			count = count + 1
		end
		lines = lines + 1
		if lines % 20000 == 0 then
			task.wait()
		end
	end
	return count
end

local function ingestTidakBakuList(body)
	local count = 0
	for line in body:gmatch("[^\r\n]+") do
		local w = normalizeAlpha(line)
		if #w >= 2 and w:match("^[a-z]+$") and not tidakBakuSet[w] then
			tidakBakuSet[w] = true
			count = count + 1
		end
	end
	return count
end

local function ingestBakuCsv(body)
	local bakuAdded = 0
	local tidakAdded = 0
	local resmiMap = {}

	for line in body:gmatch("[^\r\n]+") do
		local trimmed = line:match("^%s*(.-)%s*$") or ""
		if #trimmed > 2 and not startsWithExact(trimmed, "salah;") then
			local salah, benar = trimmed:match("^([^;]+);([^;]+)")
			if salah and benar then
				salah = normalizeAlpha(salah)
				benar = normalizeAlpha(benar)
				if isPhoneticallyClean(benar) then
					resmiMap[benar] = true
					addWord(benar, 1, true)
					bakuAdded = bakuAdded + 1
				end
				if #salah >= 2 and salah:match("^[a-z]+$") and salah ~= benar then
					if not tidakBakuSet[salah] then
						tidakBakuSet[salah] = true
						tidakAdded = tidakAdded + 1
					end
				end
			end
		end
	end
	for w in pairs(resmiMap) do
		if tidakBakuSet[w] then
			tidakBakuSet[w] = nil
			tidakAdded = math.max(0, tidakAdded - 1)
		end
	end
	return bakuAdded, tidakAdded
end

local function fetchWithCache(cacheName, urls, bypassCache)
	if not bypassCache then
		local cached = readCache(cacheName)
		if cached then
			return true, cached, "cache"
		end
	end
	for _, url in ipairs(urls) do
		local ok, body = safeHttpGet(url, 2)
		if ok and #body > 100 then
			writeCache(cacheName, body)
			return true, body, url
		end
	end
	return false, nil, nil
end

local function loadAllDictionaries(bypassCache)
	if isLoadingDict then
		return
	end
	isLoadingDict = true
	dictLoaded = false

	allWords = {}
	wordTier = {}
	commonWordSet = {}
	tidakBakuSet = {}
	goldWordCount = 0
	extendedWordCount = 0
	commonWordCount = 0
	tidakBakuCount = 0

	local sourceLabel = "Offline Emergency"
	local loadedCustomDB = false

	-- LAYER 1: Database 3-Tier Bersih (prodhokter + damzaky) dari repo user / cache
	safeSetDesc(statusUI.paragStatus, "Memuat Database KBBI 3-Tier Tervalidasi...")
	local goldUrls, extUrls, comUrls, tbUrls = {}, {}, {}, {}
	for _, base in ipairs(PRIMARY_DB_BASES) do
		goldUrls[#goldUrls + 1] = base .. "/kbbi_gold.txt"
		extUrls[#extUrls + 1] = base .. "/kbbi_extended.txt"
		comUrls[#comUrls + 1] = base .. "/kbbi_common.txt"
		tbUrls[#tbUrls + 1] = base .. "/kbbi_tidak_baku.txt"
	end

	local okGold, bodyGold, goldSrc = fetchWithCache("kbbi_gold.txt", goldUrls, bypassCache)
	if okGold and bodyGold then
		ingestWordList(bodyGold, 1, true, false)
		loadedCustomDB = true
		sourceLabel = (goldSrc == "cache") and "Cache Lokal (DB 3-Tier)" or ("GitHub " .. REPO_OWNER .. "/" .. REPO_NAME)

		local okExt, bodyExt = fetchWithCache("kbbi_extended.txt", extUrls, bypassCache)
		if okExt and bodyExt then
			ingestWordList(bodyExt, 2, true, false)
		end

		local okCom, bodyCom = fetchWithCache("kbbi_common.txt", comUrls, bypassCache)
		if okCom and bodyCom then
			commonWordCount = ingestCommonList(bodyCom)
		end

		local okTb, bodyTb = fetchWithCache("kbbi_tidak_baku.txt", tbUrls, bypassCache)
		if okTb and bodyTb then
			tidakBakuCount = ingestTidakBakuList(bodyTb)
		end
	end

	-- LAYER 2: LIVE FALLBACK TERFILTER KETAT -> damzaky legacy (Tier 1) + damzaky list (Tier 2 tersaring) + prodhokter baku!
	if not loadedCustomDB then
		safeSetDesc(statusUI.paragStatus, "Memuat KBBI langsung dari mirror damzaky + prodhokter...")

		-- 2a. Muat kata populer harian dulu sebagai Tier 1 Gold + Common (bebas noise OCR!)
		local okLeg, bodyLeg, legSrc = fetchWithCache("upstream_damzaky_legacy.txt", { UPSTREAM_MIRRORS.damzaky_legacy }, bypassCache)
		if okLeg and bodyLeg then
			ingestWordList(bodyLeg, 1, true, true)
			sourceLabel = (legSrc == "cache") and "Cache Lokal (damzaky + prodhokter)" or "Live Mirror (damzaky + prodhokter)"
		end

		-- 2b. Muat kamus lengkap damzaky sebagai Tier 2 dengan filter fonetik ketat (tolak aabi, aabinomin, dll)
		safeSetDesc(statusUI.paragStatus, "Menyaring kamus lengkap & daftar baku/tidak baku...")
		local okMain, bodyMain = fetchWithCache("upstream_damzaky_main.txt", { UPSTREAM_MIRRORS.damzaky_main }, bypassCache)
		if okMain and bodyMain then
			ingestWordList(bodyMain, 2, true, false)
			if sourceLabel == "Offline Emergency" then
				sourceLabel = "Live Mirror (damzaky)"
			end
		end

		-- 2c. Muat daftar resmi kata baku / tidak baku dari prodhokter
		local okBaku, bodyBaku = fetchWithCache("upstream_prodhokter_baku.csv", { UPSTREAM_MIRRORS.prodhokter_baku }, bypassCache)
		if okBaku and bodyBaku then
			ingestBakuCsv(bodyBaku)
		end
	end

	-- LAYER 3: Pastikan seluruh 272 kata inti KBBI baku selalu hadir di Tier 1 Gold + Common
	for _, list in pairs(EMERGENCY_WORDS) do
		for _, w in ipairs(list) do
			addWord(w, 1, true)
			if not commonWordSet[w] then
				commonWordSet[w] = true
				commonWordCount = commonWordCount + 1
			end
		end
	end

	tidakBakuCount = 0
	for _ in pairs(tidakBakuSet) do
		tidakBakuCount = tidakBakuCount + 1
	end

	safeSetDesc(statusUI.paragStatus, "Membangun 4 indeks prefix (1H, 2H, 3H, 4H) untuk " .. formatNumber(#allWords) .. " kata...")
	buildIndex()

	dictLoaded = #allWords > 0
	isLoadingDict = false

	dictSourceSummary = string.format(
		"Total: %s kata KBBI bersih\n• KBBI Gold (Tier 1): %s | Extended (Tier 2): %s\n• Kata Populer: %s | Tidak Baku Diblokir: %s\n• Indeks Prefix: 1H=%d | 2H=%d | 3H=%s | 4H=%s\n• Sumber: %s",
		formatNumber(#allWords),
		formatNumber(goldWordCount),
		formatNumber(extendedWordCount),
		formatNumber(commonWordCount),
		formatNumber(tidakBakuCount),
		prefixCoverage[1],
		prefixCoverage[2],
		formatNumber(prefixCoverage[3]),
		formatNumber(prefixCoverage[4]),
		sourceLabel
	)
	safeSetDesc(statusUI.paragDictInfo, dictSourceSummary)

	if #allWords > 500 then
		safeSetDesc(statusUI.paragStatus, "Siap! " .. formatNumber(#allWords) .. " kata KBBI tervalidasi (" .. sourceLabel .. ").")
		notify("Database KBBI Siap!", formatNumber(#allWords) .. " kata | Validasi ketat 1-4H aktif!", 4, "check")
	else
		safeSetDesc(statusUI.paragStatus, "Mode Offline: " .. formatNumber(#allWords) .. " kata inti KBBI aktif.")
		notify("Mode Offline", "Koneksi terbatas, kata inti KBBI aktif.", 4, "wifi-off")
	end
end

-- ============================================================================
-- SELF-TEST SUITE WAJIB (TEST A - TEST G) LANGSUNG DI DATABASE AKTIF
-- ============================================================================
local function runMandatorySelfTests()
	if not dictLoaded then
		return "Database belum selesai dimuat. Tunggu sebentar lalu coba lagi."
	end

	local lines = {}
	local passCount = 0
	local totalTests = 7

	local function record(name, passed, detail)
		if passed then
			passCount = passCount + 1
		end
		local line = string.format("[%s] %s -> %s", passed and "PASS" or "FAIL", name, detail)
		lines[#lines + 1] = line
		print("[SambungKata SelfTest] " .. line)
	end

	-- Test A: Prefix "A"
	local resA = selectWordForPrefix("A", { allowUsedReset = false, requireLonger = true })
	local okA = resA.status == "OK" and resA.word ~= nil and startsWithExact(resA.word, "a") and wordTier[resA.word] ~= nil
	record("Test A (Prefix 'A')", okA, resA.status .. " | word=" .. tostring(resA.word))

	-- Test B: Prefix "AN"
	local resB = selectWordForPrefix("AN", { allowUsedReset = false, requireLonger = true })
	local okB = resB.status == "OK" and resB.word ~= nil and startsWithExact(resB.word, "an") and wordTier[resB.word] ~= nil
	record("Test B (Prefix 'AN')", okB, resB.status .. " | word=" .. tostring(resB.word))

	-- Test C: Prefix "KAN"
	local resC = selectWordForPrefix("KAN", { allowUsedReset = false, requireLonger = true })
	local okC = resC.status == "OK" and resC.word ~= nil and startsWithExact(resC.word, "kan") and wordTier[resC.word] ~= nil
	record("Test C (Prefix 'KAN')", okC, resC.status .. " | word=" .. tostring(resC.word))

	-- Test D: Prefix "AKAN"
	local resD = selectWordForPrefix("AKAN", { allowUsedReset = false, requireLonger = false })
	local okD = resD.status == "OK" and resD.word ~= nil and startsWithExact(resD.word, "akan") and wordTier[resD.word] ~= nil
	record("Test D (Prefix 'AKAN')", okD, resD.status .. " | word=" .. tostring(resD.word))

	-- Test E: Prefix tanpa kandidat ("QQZX")
	local resE = selectWordForPrefix("QQZX", { allowUsedReset = false, requireLonger = false })
	local okE = resE.status == "NO_VALID_CANDIDATE" and resE.word == nil
	record("Test E (No Candidate 'QQZX')", okE, resE.status .. " | word=" .. tostring(resE.word))

	-- Test F: Kandidat tidak ada di database ("audilan" untuk prefix "A")
	local stF, rsnF = validateCandidate("audilan", "A")
	local okF = stF == "REJECTED" and rsnF == "NOT_IN_DATABASE"
	record("Test F (Not in DB 'audilan')", okF, stF .. " (" .. tostring(rsnF) .. ")")

	-- Test G: Kandidat memiliki prefix salah ("kantor" untuk prefix "A")
	local stG, rsnG = validateCandidate("kantor", "A")
	local okG = stG == "REJECTED" and rsnG == "WRONG_PREFIX"
	record("Test G (Wrong Prefix 'kantor'/'A')", okG, stG .. " (" .. tostring(rsnG) .. ")")

	local summary = string.format("Hasil Self-Test: %d/%d PASS\n%s", passCount, totalTests, table.concat(lines, "\n"))
	safeSetDesc(statusUI.paragTestResult, summary)
	return summary
end

_G.SambungKataRunTests = runMandatorySelfTests

-- ============================================================================
-- CORE AUTO-TYPE ENGINE (EXCLUSIVE SESSION LOCK + ZERO ASYNC BACKSPACE RACE!)
-- ============================================================================
local function forceReset()
	-- Batalkan seluruh coroutine sesi lama secara instan lewat monotonic ID!
	activeSessionId = activeSessionId + 1
	stopRequested = true
	isTyping = false
	typingStartTime = nil
	-- TIDAK mengirim pressBackspaces async di sini agar tidak bertabrakan dengan ketikan berikutnya!
end

local function updateStatsDisplay(lastWord, usedPrefixLen)
	if not statusUI.paragStats then
		return
	end
	if not lastWord then
		safeSetDesc(
			statusUI.paragStats,
			"Skor: " .. totalScore
				.. " | Terpakai: " .. usedCount
				.. "\nBerhasil: " .. successCount
				.. " | Ditolak: " .. rejectedCount
		)
		return
	end

	local targetLen = resolveTargetChainLen(usedPrefixLen or 2)
	local targetSuf = getSuffix(lastWord, targetLen)
	local nextOpts = countOptionsForPrefix(targetSuf)
	safeSetDesc(
		statusUI.paragStats,
		"Terakhir: " .. lastWord:upper()
			.. "\nLawan (" .. targetLen .. "H '" .. targetSuf:upper() .. "...'): " .. nextOpts .. " opsi (" .. getDifficultyLabel(nextOpts) .. ")"
			.. "\nSkor: " .. totalScore .. " | Terpakai: " .. usedCount
			.. "\nBerhasil: " .. successCount .. " | Ditolak: " .. rejectedCount
	)
end

local function attemptTypeWord(word, prefix, expectedPrefixUpper, sessionId)
	if not isSessionActive(sessionId) then
		return "stopped", nil
	end

	safeSetDesc(statusUI.paragStatus, "Mengetik: " .. word:upper())

	-- Bersihkan sisa huruf sebelumnya secara sinkron dalam sesi yang terkunci
	if typedCharCount > 0 then
		pressBackspaces(typedCharCount + 2, sessionId)
		typedCharCount = 0
	end

	if startDelayMs > 0 then
		local waited = 0
		local targetSec = startDelayMs / 1000
		while waited < targetSec do
			if not isSessionActive(sessionId) then
				return "stopped", nil
			end
			task.wait(0.03)
			waited = waited + 0.03
		end
	end

	-- Cek ulang apakah awalan di layar masih sama sebelum mulai mengetik!
	if expectedPrefixUpper then
		local livePrefix = detectCurrentPrefix()
		if livePrefix and livePrefix ~= expectedPrefixUpper then
			debugLog("Batal ketik: awalan berubah dari " .. expectedPrefixUpper .. " -> " .. livePrefix)
			return "stopped", nil
		end
	end

	local count, remainder, typeStatus = typeWordStrict(word, prefix, sessionId)
	if count == -1 then
		-- Diblokir oleh hard validation gate!
		return "rejected", "invalid"
	end
	if typeStatus == "ABORTED" or not isSessionActive(sessionId) then
		typedCharCount = math.max(0, count)
		return "stopped", nil
	end

	typedCharCount = count
	task.wait(0.07)
	pressEnter(sessionId)

	-- Multi-signal verification polling (maks ~0.60s)
	local pollDuration = 0.60
	local elapsed = 0
	local confirmedAccepted = false
	local sameEndingAsPrefix = expectedPrefixUpper
		and #expectedPrefixUpper > 0
		and getSuffix(word:lower(), #expectedPrefixUpper) == expectedPrefixUpper:lower()

	while elapsed < pollDuration do
		if not isSessionActive(sessionId) then
			return "stopped", nil
		end
		task.wait(0.05)
		elapsed = elapsed + 0.05

		if autoRetryEnabled then
			local rejected, reason, rawMsg = detectRejectionPopup()
			if rejected then
				debugLog("Popup tolak (" .. tostring(reason) .. "): " .. tostring(rawMsg))
				task.wait(0.08)
				pressBackspaces(typedCharCount + 2, sessionId)
				typedCharCount = 0
				rejectedCount = rejectedCount + 1
				return "rejected", reason or "invalid"
			end
		end

		if expectedPrefixUpper and elapsed >= 0.25 then
			local nowPrefix = detectCurrentPrefix()
			if nowPrefix ~= expectedPrefixUpper then
				local lateRej, lateReason = detectRejectionPopup()
				if autoRetryEnabled and lateRej then
					task.wait(0.08)
					pressBackspaces(typedCharCount + 2, sessionId)
					typedCharCount = 0
					rejectedCount = rejectedCount + 1
					return "rejected", lateReason or "invalid"
				end
				confirmedAccepted = true
				break
			end
		end

		if elapsed >= 0.20 then
			local okTb, tb = pcall(function()
				return UserInputService:GetFocusedTextBox()
			end)
			if okTb and tb and tb.Text == "" then
				confirmedAccepted = true
				break
			end
		end
	end

	if confirmedAccepted then
		typedCharCount = 0
		return "ok", nil
	end

	if autoRetryEnabled then
		local okTb, tb = pcall(function()
			return UserInputService:GetFocusedTextBox()
		end)
		if okTb and tb and #tb.Text > 0 then
			local tbLower = tb.Text:lower()
			if (#remainder > 0 and tbLower:find(remainder, 1, true)) or tbLower:find(word:lower(), 1, true) then
				debugLog("Silent reject (TextBox masih terisi): " .. word)
				pressBackspaces(typedCharCount + 2, sessionId)
				typedCharCount = 0
				rejectedCount = rejectedCount + 1
				return "rejected", "invalid"
			end
		end

		if expectedPrefixUpper and not sameEndingAsPrefix then
			task.wait(0.12)
			local recheckPrefix = detectCurrentPrefix()
			if recheckPrefix == expectedPrefixUpper then
				debugLog("Silent reject (prefix tidak berubah): " .. word)
				pressBackspaces(typedCharCount + 2, sessionId)
				typedCharCount = 0
				rejectedCount = rejectedCount + 1
				return "rejected", "invalid"
			end
		end
	end

	typedCharCount = 0
	return "ok", nil
end

local function autoTypeWithRetry(prefix, explicitWord)
	if not dictLoaded or not isAlive then
		return
	end

	local cleanPrefix = normalizeAlpha(prefix)
	if #cleanPrefix == 0 or not cleanPrefix:match("^[a-z]+$") then
		return
	end

	-- Hentikan sesi lama secara bersih sebelum memulai sesi baru
	if isTyping then
		activeSessionId = activeSessionId + 1
		stopRequested = true
		local waited = 0
		repeat
			task.wait(0.05)
			waited = waited + 0.05
		until not isTyping or waited > 3
		if isTyping then
			forceReset()
		end
	end

	activeSessionId = activeSessionId + 1
	local mySession = activeSessionId
	isTyping = true
	stopRequested = false
	lastTurnSucceeded = false
	typingStartTime = tick()

	local expectedPrefixUpper = cleanPrefix:upper()
	local prefixLen = #cleanPrefix

	task.spawn(function()
		local attempts = 0
		local succeeded = false
		local tempSkip = {}

		while attempts < maxRetries and isSessionActive(mySession) do
			attempts = attempts + 1

			local chosenWord = nil
			local level = 0
			local score = 0

			if attempts == 1 and explicitWord then
				local vSt = validateCandidate(explicitWord, cleanPrefix, {
					allowTidakBaku = false,
					allowSuspicious = false,
					requireLonger = false,
					tempSkip = tempSkip,
				})
				if vSt == "VALID" then
					chosenWord = normalizeAlpha(explicitWord)
					score = scoreWord(chosenWord, currentStrategy, prefixLen)
				end
			end

			if not chosenWord then
				local sel = selectWordForPrefix(cleanPrefix, {
					requireLonger = true,
					allowExactFallback = true,
					tempSkip = tempSkip,
				})
				if sel.status ~= "OK" or not sel.word then
					safeSetDesc(statusUI.paragStatus, "NO_VALID_CANDIDATE untuk awalan: " .. expectedPrefixUpper)
					debugLog("NO_VALID_CANDIDATE untuk awalan: " .. expectedPrefixUpper)
					break
				end
				chosenWord = sel.word
				level = sel.level
				score = sel.score
			end

			tempSkip[chosenWord] = true

			local targetLen = resolveTargetChainLen(prefixLen)
			local targetSuf = getSuffix(chosenWord, targetLen):lower()
			local oppOpts = countOptionsForPrefix(targetSuf)
			local tierTag = (wordTier[chosenWord] == 1) and (commonWordSet[chosenWord] and "[GOLD+]" or "[GOLD]") or "[EXT]"
			local levelTag = level > 0 and ("L" .. level) or "Manual"
			local attemptNote = attempts > 1 and (" | Retry #" .. attempts) or ""

			safeSetDesc(
				statusUI.paragWords,
				chosenWord:upper() .. " " .. tierTag .. " (" .. levelTag .. ", Skor: " .. math.floor(score or 0) .. ")"
					.. "\nAwalan (" .. prefixLen .. "H): " .. expectedPrefixUpper .. attemptNote
					.. "\nTarget Lawan (" .. targetLen .. "H '" .. targetSuf:upper() .. "'): " .. oppOpts .. " opsi (" .. getDifficultyLabel(oppOpts) .. ")"
			)

			local result, rejectReason = attemptTypeWord(chosenWord, cleanPrefix, expectedPrefixUpper, mySession)
			if result == "ok" then
				markWordUsed(chosenWord)
				lastTypedWord = chosenWord
				totalScore = totalScore + #chosenWord
				successCount = successCount + 1

				updateStatsDisplay(chosenWord, prefixLen)
				safeSetDesc(statusUI.paragStatus, "Berhasil: " .. chosenWord:upper())
				succeeded = true
				lastTurnSucceeded = true
				break
			elseif result == "rejected" then
				if rejectReason == "used" then
					markWordUsed(chosenWord)
					safeSetDesc(statusUI.paragStatus, "Sudah dipakai: " .. chosenWord:upper() .. " -> cari kata lain...")
				else
					markWordBlacklisted(chosenWord)
					safeSetDesc(statusUI.paragStatus, "Ditolak: " .. chosenWord:upper() .. " (blacklist) -> retry...")
				end
				updateStatsDisplay(lastTypedWord, prefixLen)
				task.wait(0.20)
			elseif result == "stopped" then
				safeSetDesc(statusUI.paragStatus, "Pengetikan dihentikan.")
				break
			end
		end

		if mySession == activeSessionId then
			if not succeeded and not stopRequested and isAlive then
				safeSetDesc(statusUI.paragStatus, "Selesai / tidak ada kandidat valid tersisa untuk: " .. expectedPrefixUpper)
			end
			isTyping = false
			stopRequested = false
			typingStartTime = nil
		end
	end)
end

-- ============================================================================
-- WINDUI INTERFACE (100% Open Source & Free)
-- ============================================================================
local Window = WindUI:CreateWindow({
	Title = "Sambung Kata Smart AI",
	Author = "Open Source • Database-First 1-4H",
	Folder = "SambungKata_OpenSource",
	Icon = "book-open",
	Theme = "Dark",
	Size = UDim2.fromOffset(595, 455),
	ToggleKey = Enum.KeyCode.RightControl,
	NewElements = true,
	HideSearchBar = false,
	OpenButton = {
		Title = "Sambung Kata",
		Icon = "book-open",
		CornerRadius = UDim.new(1, 0),
		StrokeThickness = 2,
		Enabled = true,
		Draggable = true,
		OnlyMobile = false,
		Scale = 0.55,
		Color = ColorSequence.new(
			Color3.fromHex("#38BDF8"),
			Color3.fromHex("#6366F1")
		),
	},
})

pcall(function()
	Window:Tag({
		Title = "v" .. SCRIPT_VERSION .. " FREE",
		Icon = "github",
		Color = Color3.fromHex("#10B981"),
		Border = true,
	})
end)

-- TAB 1: UTAMA
local MainTab = Window:Tab({
	Title = "Utama",
	Icon = "house",
	Border = true,
})

do
	local StatusSection = MainTab:Section({
		Title = "Monitor Live",
		Opened = true,
	})

	statusUI.paragStatus = StatusSection:Paragraph({
		Title = "Status Sistem",
		Desc = "Menyiapkan database KBBI tervalidasi...",
	})

	statusUI.paragDetect = StatusSection:Paragraph({
		Title = "Deteksi Awalan (1-4 Huruf)",
		Desc = "Menunggu giliran / huruf dari game...",
	})

	statusUI.paragWords = StatusSection:Paragraph({
		Title = "Kata Dipilih AI",
		Desc = "-",
	})

	statusUI.paragStats = StatusSection:Paragraph({
		Title = "Statistik & Rantai Kata",
		Desc = "Skor: 0 | Terpakai: 0\nBerhasil: 0 | Ditolak: 0",
	})

	local EngineSection = MainTab:Section({
		Title = "Mesin Auto-Type",
		Opened = true,
	})

	EngineSection:Toggle({
		Title = "Auto Detect Huruf",
		Desc = "Membaca otomatis awalan 1, 2, 3, atau 4 huruf dari UI game.",
		Value = true,
		Callback = function(v)
			autoDetectEnabled = v
			if not v then
				lastDetectedPrefix = ""
				safeSetDesc(statusUI.paragDetect, "Deteksi dimatikan.")
			end
		end,
	})

	EngineSection:Toggle({
		Title = "Auto Type Otomatis",
		Desc = "Langsung mengetik kata tervalidasi KBBI saat awalan terdeteksi.",
		Value = true,
		Callback = function(v)
			autoTypeEnabled = v
			safeSetDesc(statusUI.paragStatus, v and "Auto Type aktif." or "Auto Type dimatikan (mode saran saja).")
		end,
	})

	EngineSection:Toggle({
		Title = "Auto Retry Kata Ditolak",
		Desc = "Otomatis hapus, klasifikasi (terpakai/invalid), dan pilih kata valid lain.",
		Value = true,
		Callback = function(v)
			autoRetryEnabled = v
		end,
	})

	EngineSection:Toggle({
		Title = "Humanize Ketikan (Anti-Robot)",
		Desc = "Tambahkan variasi jeda ketik alami agar terlihat seperti manusia.",
		Value = true,
		Callback = function(v)
			humanizeTyping = v
		end,
	})

	EngineSection:Toggle({
		Title = "Hindari Kata Tidak Baku",
		Desc = "Blokir 3.200+ kata tidak baku & redirect KBBI (praktek, apotik, kwiz, dll).",
		Value = true,
		Callback = function(v)
			blockTidakBaku = v
		end,
	})

	EngineSection:Toggle({
		Title = "Gunakan KBBI Extended (Tier 2)",
		Desc = "Pakai cadangan 21rb+ kata tambahan jika KBBI Gold habis.",
		Value = true,
		Callback = function(v)
			useExtendedDict = v
		end,
	})

	EngineSection:Toggle({
		Title = "Prediksi Otomatis (Fallback)",
		Desc = "Default MATI. Hanya aktifkan jika UI game tidak terdeteksi otomatis.",
		Value = false,
		Callback = function(v)
			predictFallbackEnabled = v
		end,
	})

	local TimingSection = MainTab:Section({
		Title = "Kecepatan & Timing",
		Opened = true,
	})

	TimingSection:Dropdown({
		Title = "Kecepatan Mengetik",
		Desc = "Atur jeda antar huruf saat mengetik otomatis.",
		Values = {
			"Slow (Santai)",
			"Natural (Rekomendasi)",
			"Fast (Cepat)",
			"Ultra (Sangat Cepat)",
			"Instant (Kilat)",
		},
		Value = currentSpeedName,
		Callback = function(selected)
			if type(selected) == "string" and SPEED_PRESETS[selected] then
				currentSpeedName = selected
			end
		end,
	})

	TimingSection:Slider({
		Title = "Delay Awal Sebelum Ketik (ms)",
		Desc = "Jeda setelah awalan muncul agar input game siap (hindari huruf pertama hilang).",
		Step = 10,
		IsTooltip = true,
		Value = {
			Min = 0,
			Max = 1500,
			Default = startDelayMs,
		},
		Callback = function(val)
			local num = tonumber(val)
			if num then
				startDelayMs = math.clamp(math.floor(num), 0, 1500)
			end
		end,
	})

	TimingSection:Slider({
		Title = "Batas Maksimal Retry",
		Desc = "Jumlah percobaan ulang otomatis jika kata ditolak server.",
		Step = 1,
		IsTooltip = true,
		Value = {
			Min = 1,
			Max = 12,
			Default = maxRetries,
		},
		Callback = function(val)
			local num = tonumber(val)
			if num then
				maxRetries = math.clamp(math.floor(num), 1, 12)
			end
		end,
	})

	local ControlSection = MainTab:Section({
		Title = "Kontrol Cepat",
		Opened = true,
	})

	ControlSection:Button({
		Title = "Ketik Kata Terbaik Sekarang",
		Desc = "Trigger manual berdasarkan huruf di layar saat ini.",
		Icon = "send",
		Callback = function()
			if not dictLoaded then
				notify("Sambung Kata", "Kamus masih dimuat, tunggu sebentar.", 2, "clock")
				return
			end
			if isTyping then
				notify("Sambung Kata", "Sedang mengetik kata...", 2, "loader")
				return
			end
			local det = detectCurrentPrefix()
			local activePrefix = det or lastDetectedPrefix
			if not activePrefix or activePrefix == "" then
				notify("Sambung Kata", "Belum ada awalan yang terdeteksi.", 2, "circle-alert")
				return
			end
			lastDetectedPrefix = activePrefix
			autoTypeWithRetry(activePrefix:lower())
		end,
	})

	ControlSection:Button({
		Title = "Cek Deteksi Layar Sekarang",
		Desc = "Tes apakah awalan 1-4 huruf di layar terbaca & cek jumlah kandidat valid.",
		Icon = "search",
		Callback = function()
			local det, method = detectCurrentPrefix()
			if det and det ~= "" then
				local avail = countOptionsForPrefix(det:lower())
				safeSetDesc(statusUI.paragDetect, "Terdeteksi (" .. #det .. "H): " .. det .. " via " .. tostring(method) .. "\nKata tersedia: " .. formatNumber(avail))
				notify("Deteksi Berhasil", "Awalan " .. det .. " (" .. #det .. "H) -> " .. formatNumber(avail) .. " kata", 3, "check")
			else
				notify("Deteksi Kosong", "Belum ada label awalan aktif di layar.", 3, "circle-alert")
			end
		end,
	})

	ControlSection:Button({
		Title = "Stop Typing",
		Desc = "Hentikan paksa sesi mengetik saat ini.",
		Icon = "square",
		Callback = function()
			forceReset()
			safeSetDesc(statusUI.paragStatus, "Pengetikan dihentikan paksa.")
		end,
	})

	ControlSection:Button({
		Title = "Hapus Kata di Input",
		Desc = "Kirim Backspace sesuai jumlah huruf yang terakhir diketik.",
		Icon = "delete",
		Callback = function()
			if isTyping then
				notify("Sambung Kata", "Tunggu proses ketik selesai atau tekan Stop.", 2, "clock")
				return
			end
			if typedCharCount > 0 then
				local cnt = typedCharCount
				typedCharCount = 0
				task.spawn(function()
					pressBackspaces(cnt, activeSessionId)
					safeSetDesc(statusUI.paragStatus, "Berhasil menghapus " .. cnt .. " huruf.")
				end)
			else
				notify("Sambung Kata", "Tidak ada sisa huruf di input.", 2, "info")
			end
		end,
	})

	ControlSection:Button({
		Title = "Reset Kata Terpakai (Match Baru)",
		Desc = "Kosongkan riwayat match ini (tetap simpan blacklist kata invalid).",
		Icon = "rotate-ccw",
		Callback = function()
			usedWords = {}
			usedCount = 0
			totalScore = 0
			successCount = 0
			rejectedCount = 0
			lastDetectedPrefix = ""
			lastTypedWord = nil
			rebuildUnusedCounters()
			updateStatsDisplay(nil)
			safeSetDesc(statusUI.paragStatus, "Siap untuk match baru!")
			notify("Match Baru", "Riwayat kata terpakai direset.", 2, "check")
		end,
	})

	ControlSection:Button({
		Title = "Reset Blacklist Saja",
		Desc = "Hapus daftar kata yang pernah ditolak server.",
		Icon = "eraser",
		Callback = function()
			rejectedBlacklist = {}
			rebuildUnusedCounters()
			notify("Blacklist", "Blacklist kata ditolak dikosongkan.", 2, "check")
		end,
	})
end

-- TAB 2: AI & STRATEGI 1-4 HURUF
do
	local StrategyTab = Window:Tab({
		Title = "AI & Filter",
		Icon = "sliders-horizontal",
		Border = true,
	})

	local ModeSection = StrategyTab:Section({
		Title = "Kecerdasan Pemilihan Kata (Database-First)",
		Opened = true,
	})

	ModeSection:Dropdown({
		Title = "Mode Strategi AI",
		Desc = "Balanced mengutamakan kata KBBI umum alami; Killer mengutamakan jebakan agresif.",
		Values = STRATEGY_MODES,
		Value = currentStrategy,
		Callback = function(selected)
			if type(selected) == "string" then
				currentStrategy = selected
				safeSetDesc(statusUI.paragStatus, "Strategi AI: " .. selected)
			end
		end,
	})

	ModeSection:Dropdown({
		Title = "Mode Target Panjang Rantai",
		Desc = "Auto menyesuaikan jebakan dengan panjang awalan 1H, 2H, 3H, atau 4H.",
		Values = CHAIN_LENGTH_MODES,
		Value = currentChainMode,
		Callback = function(selected)
			if type(selected) == "string" then
				currentChainMode = selected
				safeSetDesc(statusUI.paragStatus, "Mode Rantai: " .. selected)
			end
		end,
	})

	ModeSection:Toggle({
		Title = "2-Ply Lookahead (Anti-Bumerang)",
		Desc = "Cek potensi balasan lawan saat opsi lawan <= 5 kata.",
		Value = true,
		Callback = function(v)
			enableLookahead = v
		end,
	})

	ModeSection:Paragraph({
		Title = "Aturan Ketat Validasi (Zero Fabrication)",
		Desc = "1. Database First: Hanya memilih kata yang eksis di KBBI.\n"
			.. "2. Validation First: Wajib cocok prefix eksak di posisi 1 (case-insensitive).\n"
			.. "3. Indeks Terpisah: Prefix 1H, 2H, 3H, dan 4H tidak pernah dipotong paksa.\n"
			.. "4. Jika kosong: Return NO_VALID_CANDIDATE (tidak pernah mengarang kata!).\n"
			.. "5. Exclusive Session Lock: Anti tabrakan ketikan / backspace.",
	})

	local FilterSection = StrategyTab:Section({
		Title = "Filter Akhiran (1H, 2H, 3H & Kustom)",
		Opened = true,
	})

	local dropdownFilter1 = FilterSection:Dropdown({
		Title = "Filter Akhiran 1 Huruf",
		Desc = "Prioritaskan kata berakhiran huruf tertentu (bisa pilih banyak).",
		Values = SINGLE_SUFFIX_OPTIONS,
		Value = {},
		Multi = true,
		AllowNone = true,
		SearchBarEnabled = true,
		Callback = function(selected)
			filter1 = {}
			if type(selected) == "table" then
				for _, item in ipairs(selected) do
					local s = type(item) == "table" and item.Title or item
					if type(s) == "string" and #s == 1 then
						filter1[s:lower()] = true
					end
				end
			end
		end,
	})

	local dropdownFilter2 = FilterSection:Dropdown({
		Title = "Filter Akhiran 2 Huruf",
		Desc = "Prioritaskan akhiran 2 huruf sulit seperti KS, IF, NG, UH, OX, dll.",
		Values = DOUBLE_SUFFIX_OPTIONS,
		Value = {},
		Multi = true,
		AllowNone = true,
		SearchBarEnabled = true,
		Callback = function(selected)
			filter2 = {}
			if type(selected) == "table" then
				for _, item in ipairs(selected) do
					local s = type(item) == "table" and item.Title or item
					if type(s) == "string" and #s == 2 then
						filter2[s:lower()] = true
					end
				end
			end
		end,
	})

	local dropdownFilter3 = FilterSection:Dropdown({
		Title = "Filter Akhiran 3 Huruf",
		Desc = "Cocok untuk mode 3 huruf (mis. EKS, OID, ISM, ION, UNG).",
		Values = TRIPLE_SUFFIX_OPTIONS,
		Value = {},
		Multi = true,
		AllowNone = true,
		SearchBarEnabled = true,
		Callback = function(selected)
			filter3 = {}
			if type(selected) == "table" then
				for _, item in ipairs(selected) do
					local s = type(item) == "table" and item.Title or item
					if type(s) == "string" and #s == 3 then
						filter3[s:lower()] = true
					end
				end
			end
		end,
	})

	FilterSection:Input({
		Title = "Filter Akhiran Kustom (1-4 Huruf)",
		Desc = "Pisahkan dengan koma, contoh: eks, isme, graf, ox (kosongkan untuk matikan).",
		Placeholder = "Contoh: eks, isme, graf...",
		Value = "",
		Callback = function(input)
			customSuffixes = {}
			if type(input) ~= "string" or input == "" then
				return
			end
			for token in input:lower():gmatch("[^,%s]+") do
				local clean = token:gsub("[^a-z]", "")
				if #clean >= 1 and #clean <= 4 then
					customSuffixes[#customSuffixes + 1] = clean
				end
			end
			if #customSuffixes > 0 then
				notify("Filter Kustom", "Aktif: " .. table.concat(customSuffixes, ", "):upper(), 2, "check")
			end
		end,
	})

	FilterSection:Button({
		Title = "Preset Jebakan Mematikan (1H + 2H + 3H)",
		Desc = "Aktifkan X, Z, Q, V, F + KS, IF, EX, OX + EKS, OID, ISM.",
		Icon = "zap",
		Callback = function()
			pcall(function()
				dropdownFilter1:Select({ "X", "Z", "Q", "V", "F" })
				dropdownFilter2:Select({ "KS", "IF", "EX", "OX", "UX" })
				dropdownFilter3:Select({ "EKS", "OID", "ISM" })
			end)
			filter1 = { x = true, z = true, q = true, v = true, f = true }
			filter2 = { ks = true, ["if"] = true, ex = true, ox = true, ux = true }
			filter3 = { eks = true, oid = true, ism = true }
			notify("Preset Aktif", "Filter jebakan 1H/2H/3H diaktifkan!", 3, "zap")
		end,
	})

	FilterSection:Button({
		Title = "Bersihkan Semua Filter Akhiran",
		Desc = "Matikan seluruh filter 1H, 2H, 3H, dan kustom.",
		Icon = "x",
		Callback = function()
			filter1 = {}
			filter2 = {}
			filter3 = {}
			customSuffixes = {}
			pcall(function()
				dropdownFilter1:Select({})
				dropdownFilter2:Select({})
				dropdownFilter3:Select({})
			end)
			notify("Filter Direset", "Semua filter akhiran dimatikan.", 2, "check")
		end,
	})
end

-- TAB 3: DATABASE & ANALISIS (1-4 HURUF EXPLORER)
do
	local DictTab = Window:Tab({
		Title = "Database & Cari",
		Icon = "search",
		Border = true,
	})

	local SearchSection = DictTab:Section({
		Title = "Explorer Awalan 1, 2, 3, & 4 Huruf",
		Opened = true,
	})

	local paragSearch = SearchSection:Paragraph({
		Title = "Hasil Rekomendasi AI",
		Desc = "Ketik awalan 1-4 huruf (mis: A, AN, KAN, AKAN) untuk melihat top 12 kata valid.",
	})

	SearchSection:Input({
		Title = "Cari berdasarkan Awalan (1-4+ Huruf)",
		Placeholder = "Contoh: a, an, kan, akan...",
		Value = "",
		Callback = function(input)
			if not dictLoaded or type(input) ~= "string" then
				return
			end
			local clean = normalizeAlpha(input):gsub("[^a-z]", "")
			if #clean < 1 then
				lastSearchBestWord = nil
				lastSearchPrefix = nil
				safeSetDesc(paragSearch, "Masukkan minimal 1 huruf.")
				return
			end

			local results = getValidatedCandidates(clean, {
				maxTier = 1,
				ignoreFilter = false,
				allowSuspicious = false,
				allowTidakBaku = false,
				requireLonger = false,
			})
			if #results == 0 and useExtendedDict then
				results = getValidatedCandidates(clean, {
					maxTier = 2,
					ignoreFilter = true,
					allowSuspicious = false,
					allowTidakBaku = false,
					requireLonger = false,
				})
			end
			if #results == 0 then
				lastSearchBestWord = nil
				lastSearchPrefix = nil
				safeSetDesc(paragSearch, "NO_VALID_CANDIDATE: Tidak ada kata KBBI valid untuk awalan '" .. clean:upper() .. "'.")
				return
			end

			local pLen = #clean
			local targetLen = resolveTargetChainLen(pLen)
			local scored = {}
			local total = #results
			local maxSample = math.min(total, 500)
			if total <= maxSample then
				for i = 1, total do
					local w = results[i]
					scored[#scored + 1] = { word = w, score = scoreWord(w, currentStrategy, pLen) }
				end
			else
				local headCount = 200
				for i = 1, headCount do
					local w = results[i]
					scored[#scored + 1] = { word = w, score = scoreWord(w, currentStrategy, pLen) }
				end
				local rem = total - headCount
				local step = rem / (maxSample - headCount)
				for k = 0, (maxSample - headCount) - 1 do
					local idx = math.min(total, math.floor(headCount + 1 + k * step))
					local w = results[idx]
					scored[#scored + 1] = { word = w, score = scoreWord(w, currentStrategy, pLen) }
				end
			end

			table.sort(scored, function(a, b)
				return a.score > b.score
			end)

			lastSearchBestWord = scored[1] and scored[1].word or nil
			lastSearchPrefix = clean

			local lines = {}
			for i = 1, math.min(12, #scored) do
				local w = scored[i].word
				local suf = getSuffix(w, targetLen)
				local opp = countOptionsForPrefix(suf)
				local tag = (wordTier[w] == 1) and (commonWordSet[w] and "GOLD+" or "GOLD") or "EXT"
				lines[#lines + 1] = string.format(
					"%d. %s [%s] (Skor %d | Lawan %dH '%s': %d)",
					i,
					w:upper(),
					tag,
					math.floor(scored[i].score),
					targetLen,
					suf:upper(),
					opp
				)
			end

			safeSetDesc(
				paragSearch,
				"Awalan " .. pLen .. "H '" .. clean:upper() .. "' -> " .. formatNumber(total) .. " kata valid:\n"
					.. table.concat(lines, "\n")
			)
		end,
	})

	SearchSection:Button({
		Title = "Ketik Hasil #1 dari Pencarian",
		Desc = "Langsung ketik kata peringkat #1 dari hasil explorer di atas.",
		Icon = "keyboard",
		Callback = function()
			if not lastSearchBestWord or not lastSearchPrefix then
				notify("Pencarian", "Cari awalan terlebih dahulu.", 2, "info")
				return
			end
			autoTypeWithRetry(lastSearchPrefix, lastSearchBestWord)
		end,
	})

	local AnalysisSection = DictTab:Section({
		Title = "Analisis & Validasi Kata (1H-4H)",
		Opened = true,
	})

	local paragAnalysis = AnalysisSection:Paragraph({
		Title = "Hasil Analisis",
		Desc = "Masukkan kata untuk cek validitas KBBI & sisa opsi lawan 1H, 2H, 3H, 4H.",
	})

	AnalysisSection:Input({
		Title = "Analisis Kata",
		Placeholder = "Masukkan kata lengkap...",
		Value = "",
		Callback = function(input)
			if not dictLoaded or type(input) ~= "string" then
				return
			end
			local clean = normalizeAlpha(input):gsub("[^a-z]", "")
			if #clean < 2 then
				return
			end
			local tier = wordTier[clean]
			local dictLabel = tidakBakuSet[clean] and "REJECTED: TIDAK BAKU"
				or (tier == 1 and (commonWordSet[clean] and "VALID: KBBI Gold + Populer" or "VALID: KBBI Gold Resmi")
					or (tier == 2 and "VALID: KBBI Extended (Tier 2)" or "REJECTED: NOT_IN_DATABASE"))
			local stateLabel = rejectedBlacklist[clean] and "DI-BLACKLIST"
				or (usedWords[clean] and "SUDAH DIPAKAI" or "TERSEDIA")
			local sc = tier and math.floor(scoreWord(clean, currentStrategy, 2)) or 0

			local s1, s2 = getSuffix(clean, 1), getSuffix(clean, 2)
			local s3, s4 = getSuffix(clean, 3), getSuffix(clean, 4)
			local o1, o2 = countOptionsForPrefix(s1), countOptionsForPrefix(s2)
			local o3, o4 = countOptionsForPrefix(s3), countOptionsForPrefix(s4)

			safeSetDesc(
				paragAnalysis,
				"Kata: " .. clean:upper() .. " (" .. #clean .. " huruf) | " .. stateLabel
					.. "\nValidasi: " .. dictLabel .. " | Skor: " .. sc
					.. "\n• 1H '" .. s1:upper() .. "': " .. formatNumber(o1) .. " opsi"
					.. " | 2H '" .. s2:upper() .. "': " .. formatNumber(o2) .. " opsi"
					.. "\n• 3H '" .. s3:upper() .. "': " .. formatNumber(o3) .. " opsi"
					.. " | 4H '" .. s4:upper() .. "': " .. formatNumber(o4) .. " opsi"
			)
		end,
	})

	local DictManageSection = DictTab:Section({
		Title = "Status Ekosistem Database",
		Opened = true,
	})

	statusUI.paragDictInfo = DictManageSection:Paragraph({
		Title = "Informasi Database KBBI",
		Desc = dictSourceSummary,
	})

	DictManageSection:Button({
		Title = "Reload Database KBBI (Bypass Cache)",
		Desc = "Unduh ulang database terbaru dari GitHub (otomatis fallback mirror).",
		Icon = "refresh-cw",
		Callback = function()
			if isLoadingDict then
				notify("Database", "Database sedang dimuat...", 2, "loader")
				return
			end
			task.spawn(function()
				loadAllDictionaries(true)
			end)
		end,
	})
end

-- TAB 4: PENGATURAN, SELF-TEST & INFO
do
	local SettingsTab = Window:Tab({
		Title = "Pengaturan",
		Icon = "settings",
		Border = true,
	})

	local TestSection = SettingsTab:Section({
		Title = "Pengujian Validasi Wajib (Test A - G)",
		Opened = true,
	})

	statusUI.paragTestResult = TestSection:Paragraph({
		Title = "Hasil Self-Test",
		Desc = "Klik tombol di bawah untuk menjalankan Test A-G pada database aktif.",
	})

	TestSection:Button({
		Title = "Jalankan Self-Test Wajib (Test A - G)",
		Desc = "Uji A, AN, KAN, AKAN, No-Candidate, Not-in-DB ('audilan'), & Wrong-Prefix.",
		Icon = "check",
		Callback = function()
			runMandatorySelfTests()
			notify("Self-Test Selesai", "Lihat hasil lengkap di panel atau Console F9.", 3, "check")
		end,
	})

	local UiSection = SettingsTab:Section({
		Title = "Tampilan & Kontrol UI",
		Opened = true,
	})

	UiSection:Keybind({
		Title = "Tombol Buka/Tutup UI",
		Desc = "Shortcut keyboard untuk menyembunyikan atau menampilkan jendela.",
		Value = "RightControl",
		Callback = function(keyName)
			pcall(function()
				if type(keyName) == "string" and Enum.KeyCode[keyName] then
					Window:SetToggleKey(Enum.KeyCode[keyName])
				end
			end)
		end,
	})

	UiSection:Dropdown({
		Title = "Tema WindUI",
		Desc = "Ubah warna tema tampilan interface.",
		Values = {
			"Dark",
			"Midnight",
			"Indigo",
			"Sky",
			"Emerald",
			"Violet",
			"Rose",
			"Crimson",
			"Amber",
			"Plant",
			"Monokai Pro",
			"Cotton Candy",
			"Light",
		},
		Value = "Dark",
		Callback = function(themeName)
			pcall(function()
				WindUI:SetTheme(themeName)
			end)
		end,
	})

	UiSection:Toggle({
		Title = "Debug Log (Console F9)",
		Desc = "Cetak log deteksi awalan, validasi, kata lawan, dan retry di F9.",
		Value = false,
		Callback = function(v)
			debugLogEnabled = v
		end,
	})

	local InfoSection = SettingsTab:Section({
		Title = "Tentang Ekosistem & Cleanup",
		Opened = true,
	})

	InfoSection:Paragraph({
		Title = "Sambung Kata Smart AI v" .. SCRIPT_VERSION,
		Desc = "100% Gratis & Open Source (MIT License).\nGUI: WindUI oleh Footagesus.\nDataset: prodhokter/dataset-kbbi-indonesia & damzaky/kumpulan-kata-bahasa-indonesia-KBBI.\nRepo: " .. REPO_URL,
		Buttons = {
			{
				Title = "Salin Link GitHub",
				Icon = "copy",
				Callback = function()
					if type(setclipboard) == "function" then
						pcall(setclipboard, REPO_URL)
						notify("GitHub", "Link repository disalin ke clipboard!", 2, "check")
					else
						notify("GitHub", REPO_URL, 4, "link")
					end
				end,
			},
		},
	})

	InfoSection:Button({
		Title = "Tutup & Hentikan Script (Destroy)",
		Desc = "Menghentikan seluruh background loop dan menghapus UI secara bersih.",
		Color = Color3.fromHex("#EF4444"),
		Icon = "power",
		Callback = function()
			if type(_G._SambungKataCleanup) == "function" then
				_G._SambungKataCleanup()
			end
		end,
	})
end

pcall(function()
	MainTab:Select()
end)

local function cleanup()
	if not isAlive then
		return
	end
	isAlive = false
	activeSessionId = activeSessionId + 1
	stopRequested = true
	isTyping = false
	typingStartTime = nil
	pcall(function()
		if Window and Window.Destroy then
			Window:Destroy()
		end
	end)
end

_G._SambungKataCleanup = cleanup
pcall(function()
	Window:OnDestroy(function()
		isAlive = false
		activeSessionId = activeSessionId + 1
		stopRequested = true
		isTyping = false
		typingStartTime = nil
	end)
end)

-- ============================================================================
-- BACKGROUND TASKS
-- ============================================================================

-- Task 1: Watchdog Anti-Macet
task.spawn(function()
	while isAlive do
		task.wait(2.5)
		if not isAlive then
			break
		end
		if isTyping and typingStartTime and (tick() - typingStartTime) > WATCHDOG_TIMEOUT then
			safeSetDesc(statusUI.paragStatus, "Watchdog: pengetikan macet > " .. WATCHDOG_TIMEOUT .. "d, reset sesi!")
			forceReset()
			lastDetectedPrefix = ""
		end
	end
end)

-- Task 2: Loop Auto-Detect (1-4 Huruf) & Auto-Type
task.spawn(function()
	while isAlive do
		if dictLoaded and autoDetectEnabled and not isTyping then
			local okDet, detected, detMethod = pcall(detectCurrentPrefix)
			if not okDet then
				detected = nil
				detMethod = nil
			end

			local now = tick()
			local shouldTrigger = detected
				and detected ~= ""
				and (detected ~= lastDetectedPrefix or (now - lastDetectTime) > 3.5)

			if not shouldTrigger and predictFallbackEnabled and not detected and lastTypedWord and (now - lastDetectTime) > 3.5 then
				local targetLen = resolveTargetChainLen(2)
				local predicted = getSuffix(lastTypedWord, targetLen):upper()
				if predicted ~= lastDetectedPrefix and hasPrefixInDatabase(predicted) then
					detected = predicted
					detMethod = "Prediksi Fallback"
					shouldTrigger = true
				end
			end

			if shouldTrigger and detected then
				lastDetectedPrefix = detected
				lastDetectMethod = detMethod or "-"
				lastDetectTime = now
				local availCnt = countOptionsForPrefix(detected:lower())
				safeSetDesc(
					statusUI.paragDetect,
					"Terdeteksi (" .. #detected .. " Huruf): " .. detected
						.. "\nMetode: " .. lastDetectMethod .. " | Opsi KBBI: " .. formatNumber(availCnt)
				)

				if autoTypeEnabled then
					autoTypeWithRetry(detected:lower())

					local waited = 0
					repeat
						task.wait(0.1)
						waited = waited + 0.1
					until not isTyping or not isAlive or waited > (WATCHDOG_TIMEOUT + 4)

					if not isAlive then
						break
					end
					if isTyping then
						forceReset()
						safeSetDesc(statusUI.paragStatus, "Loop timeout, sesi direset otomatis.")
					end

					task.wait(0.45)
					if lastTurnSucceeded then
						lastDetectedPrefix = ""
						lastDetectTime = 0
					else
						lastDetectTime = tick()
					end
				else
					local sel = selectWordForPrefix(detected:lower(), { requireLonger = true, allowExactFallback = true })
					if sel.status == "OK" and sel.word then
						local tLen = resolveTargetChainLen(#detected)
						local suf = getSuffix(sel.word, tLen):lower()
						local opp = countOptionsForPrefix(suf)
						local tag = (wordTier[sel.word] == 1) and (commonWordSet[sel.word] and "[GOLD+]" or "[GOLD]") or "[EXT]"
						safeSetDesc(
							statusUI.paragWords,
							"Saran: " .. sel.word:upper() .. " " .. tag .. " (L" .. sel.level .. ", Skor " .. math.floor(sel.score or 0) .. ")"
								.. "\nLawan (" .. tLen .. "H '" .. suf:upper() .. "'): " .. opp .. " opsi (" .. getDifficultyLabel(opp) .. ")"
						)
					else
						safeSetDesc(statusUI.paragWords, "NO_VALID_CANDIDATE untuk awalan: " .. detected)
					end
				end
			end
		end
		task.wait(0.22)
	end
end)

-- Task 3: Muat Database KBBI (Multi-Mirror + Cache Lokal)
task.spawn(function()
	loadAllDictionaries(false)
end)
