--[[
    Sambung Kata Smart AI & Auto-Type v3.0.0 (Open Source - Free)
    Repository : https://github.com/sofwanalfariz5-lab/NEW
    UI Library : WindUI (https://github.com/Footagesus/WindUI)
    KBBI Data  : prodhokter/dataset-kbbi-indonesia + damzaky/kumpulan-kata-bahasa-indonesia-KBBI
    License    : MIT
]]

-- Cleanup instance lama jika script dijalankan ulang (anti-dobel UI & loop)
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

-- Konfigurasi Ekosistem & Multi-Mirror Database KBBI (Anti-Gagal Muat!)
local REPO_OWNER = "sofwanalfariz5-lab"
local REPO_NAME = "NEW"
local REPO_BRANCH = "main"
local REPO_URL = "https://github.com/" .. REPO_OWNER .. "/" .. REPO_NAME
local SCRIPT_VERSION = "3.0.0"
local CACHE_VERSION = "v3"
local CACHE_FOLDER = "SambungKata_DB_" .. CACHE_VERSION

local WINDUI_URLS = {
	"https://raw.githubusercontent.com/Footagesus/WindUI/main/dist/main.lua",
	"https://github.com/Footagesus/WindUI/releases/latest/download/main.lua",
}

-- Mirror Prioritas 1: Database 3-Tier teroptimasi (prodhokter + damzaky) di repo user
local PRIMARY_DB_BASES = {
	"https://raw.githubusercontent.com/" .. REPO_OWNER .. "/" .. REPO_NAME .. "/" .. REPO_BRANCH .. "/database",
	"https://raw.githubusercontent.com/" .. REPO_OWNER .. "/sambung-kata/" .. REPO_BRANCH .. "/database",
}

-- Mirror Prioritas 2: Upstream GitHub publik yang SELALU AKTIF (zero-fail fallback!)
local UPSTREAM_MIRRORS = {
	damzaky_main = "https://raw.githubusercontent.com/damzaky/kumpulan-kata-bahasa-indonesia-KBBI/master/list_1.0.0.txt",
	damzaky_legacy = "https://raw.githubusercontent.com/damzaky/kumpulan-kata-bahasa-indonesia-KBBI/master/legacy/indonesian-words.txt",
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

-- Safe local cache helpers (opsional, tidak error jika executor tidak punya filesystem API)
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

-- Kata darurat (100% terverifikasi KBBI Gold untuk setiap huruf A-Z)
local EMERGENCY_WORDS = {
	a = { "ada", "akan", "anak", "atas", "adat", "akal", "alam", "ambil", "angin", "asli", "aktif", "abadi" },
	b = { "baru", "bisa", "buat", "baik", "bagi", "bawa", "beda", "beri", "bukan", "bulan", "benar", "besar" },
	c = { "cara", "coba", "cari", "cerita", "cukup", "calon", "cabang", "cahaya", "cepat", "cuaca", "cerdas" },
	d = { "dari", "dalam", "dapat", "darah", "dasar", "daya", "depan", "demi", "dekat", "desa", "dunia" },
	e = { "enak", "emas", "elang", "empat", "ekor", "efek", "edisi", "ekonomi", "ejaan", "elok", "energi" },
	f = { "fakta", "fisik", "fungsi", "faktor", "forum", "formal", "fokus", "foto", "fase", "figur", "filsafat" },
	g = { "guna", "guru", "gaya", "gerak", "gambar", "garis", "ganti", "gabung", "ganda", "gagal", "garam" },
	h = { "hal", "hari", "hasil", "hidup", "harga", "huruf", "hutan", "harap", "hakim", "halus", "hukum" },
	i = { "itu", "ini", "ikut", "ingin", "ingat", "ilmu", "iman", "indah", "izin", "ikat", "iklim" },
	j = { "juga", "jadi", "jalan", "jauh", "jenis", "jelas", "jumlah", "jawab", "jiwa", "jaga", "janji" },
	k = { "kali", "kata", "kita", "kerja", "karena", "kuat", "kunci", "kulit", "kalau", "kabar", "kamus" },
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

-- Kata kunci penolakan: dipisahkan antara "sudah dipakai" vs "tidak valid"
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

local SUSPICIOUS_PATTERNS = {
	"^.?$",
	"([qwxz]){3,}",
	"^[^aiueo]+$",
	"[bcdfghjklmnpqrstvwxyz]{5,}",
}

-- Daftar label UI umum agar fallback deteksi Method 3/4 tidak salah membaca tombol lobby/HUD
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
	"Balanced (Rekomendasi)",
	"Killer / Trap Lawan",
	"Safe / Anti-Reject",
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

-- State Database & Index 1-4 Huruf
local allWords = {}
local wordTier = {}            -- word -> 1 (KBBI Gold) | 2 (KBBI Extended)
local commonWordSet = {}       -- word -> true (kata populer sehari-hari)
local tidakBakuSet = {}        -- word -> true (kata tidak baku, dihindari)
local validKbbiWords = {}      -- word -> true (lolos filter kualitas fonetik)
local prefixIndex = {}         -- prefix (1..4 huruf) -> { word1, word2, ... } (Gold+Common di depan!)
local prefixUnusedCount = {}   -- prefix (1..4 huruf) -> sisa kata tersedia (real-time O(1))
local goldPrefixUnused = {}    -- prefix (1..4 huruf) -> sisa kata Tier 1 Gold tersedia (real-time O(1))
local prefixCoverage = { 0, 0, 0, 0 } -- jumlah prefix unik untuk panjang 1, 2, 3, 4

-- State Permainan
local usedWords = {}           -- kata yang sudah dipakai di match ini
local rejectedBlacklist = {}   -- kata yang ditolak server (permanen sesi ini)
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
local debugLogEnabled = false

local currentSpeedName = "Natural (Rekomendasi)"
local currentStrategy = "Balanced (Rekomendasi)"
local currentChainMode = "Auto (Ikuti Awalan 1-4 Huruf)"
local startDelayMs = 180
local maxRetries = 6

local filter1 = {}       -- [1-char lower] = true
local filter2 = {}       -- [2-char lower] = true
local filter3 = {}       -- [3-char lower] = true
local customSuffixes = {} -- { "eks", "isme", ... } (mendukung 1-4 huruf!)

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

local function startsWith(str, prefix)
	return string.sub(str, 1, #prefix) == prefix
end

local function getSuffix(word, len)
	return #word < len and word or string.sub(word, -len)
end

local function isVowel(ch)
	return ch == "a" or ch == "i" or ch == "u" or ch == "e" or ch == "o"
end

local function isSuspicious(word)
	if #word < 2 then
		return true
	end
	for _, pattern in ipairs(SUSPICIOUS_PATTERNS) do
		if word:match(pattern) then
			return true
		end
	end
	local vowelCount = 0
	for i = 1, #word do
		if isVowel(string.sub(word, i, i)) then
			vowelCount = vowelCount + 1
		end
	end
	if vowelCount == 0 then
		return true
	end
	if #word >= 4 and (vowelCount / #word) < 0.18 then
		return true
	end
	return false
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

-- Tentukan panjang akhiran target (1, 2, 3, atau 4 huruf) berdasarkan mode atau awalan aktif!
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

-- Real-time O(1) prefix unused counters untuk awalan 1, 2, 3, dan 4 huruf!
local function adjustPrefixCounters(word, delta)
	local tier = wordTier[word]
	if not tier then
		return
	end
	local maxLen = math.min(MAX_INDEX_PREFIX_LEN, #word)
	for len = 1, maxLen do
		local p = string.sub(word, 1, len)
		if prefixUnusedCount[p] then
			prefixUnusedCount[p] = math.max(0, prefixUnusedCount[p] + delta)
		end
		if tier == 1 and goldPrefixUnused[p] then
			goldPrefixUnused[p] = math.max(0, goldPrefixUnused[p] + delta)
		end
	end
end

local function markWordUsed(word)
	if not word or word == "" then
		return
	end
	word = word:lower()
	if not usedWords[word] then
		usedWords[word] = true
		usedCount = usedCount + 1
		if not rejectedBlacklist[word] then
			adjustPrefixCounters(word, -1)
		end
	end
end

local function markWordBlacklisted(word)
	if not word or word == "" then
		return
	end
	word = word:lower()
	if not rejectedBlacklist[word] then
		rejectedBlacklist[word] = true
		if not usedWords[word] then
			adjustPrefixCounters(word, -1)
		end
	end
end

local function rebuildUnusedCounters()
	prefixUnusedCount = {}
	goldPrefixUnused = {}
	for p, list in pairs(prefixIndex) do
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
		prefixUnusedCount[p] = totalAvail
		goldPrefixUnused[p] = goldAvail
	end
end

local function countOptionsForPrefix(prefix)
	prefix = prefix:lower()
	if #prefix == 0 then
		return 0
	end
	if #prefix <= MAX_INDEX_PREFIX_LEN then
		return goldPrefixUnused[prefix] or prefixUnusedCount[prefix] or 0
	end
	local bucket = prefixIndex[string.sub(prefix, 1, MAX_INDEX_PREFIX_LEN)]
	if not bucket then
		return 0
	end
	local cnt = 0
	for _, w in ipairs(bucket) do
		if startsWith(w, prefix) and not usedWords[w] and not rejectedBlacklist[w] then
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

-- Build 4-level prefix index (1, 2, 3, 4 huruf) non-blocking
-- Urutan prioritas di dalam bucket: Pass 1 = Gold+Common, Pass 2 = Gold, Pass 3 = Extended
local function buildIndex()
	prefixIndex = {}
	prefixUnusedCount = {}
	goldPrefixUnused = {}
	validKbbiWords = {}
	prefixCoverage = { 0, 0, 0, 0 }

	local function indexPass(filterFn)
		local processed = 0
		for _, word in ipairs(allWords) do
			if filterFn(word) then
				if not isSuspicious(word) then
					validKbbiWords[word] = true
				end
				local tier = wordTier[word] or 2
				local maxLen = math.min(MAX_INDEX_PREFIX_LEN, #word)
				local isAvail = (not usedWords[word]) and (not rejectedBlacklist[word])
				for len = 1, maxLen do
					local p = string.sub(word, 1, len)
					local bucket = prefixIndex[p]
					if not bucket then
						bucket = {}
						prefixIndex[p] = bucket
						prefixUnusedCount[p] = 0
						goldPrefixUnused[p] = 0
						prefixCoverage[len] = prefixCoverage[len] + 1
					end
					bucket[#bucket + 1] = word
					if isAvail then
						prefixUnusedCount[p] = prefixUnusedCount[p] + 1
						if tier == 1 then
							goldPrefixUnused[p] = goldPrefixUnused[p] + 1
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

	-- Pass 1: Gold + Common (kata KBBI baku sehari-hari paling aman)
	indexPass(function(w)
		return wordTier[w] == 1 and commonWordSet[w] == true
	end)
	-- Pass 2: Gold lainnya (KBBI resmi terverifikasi)
	indexPass(function(w)
		return wordTier[w] == 1 and not commonWordSet[w]
	end)
	-- Pass 3: Extended KBBI (Tier 2)
	indexPass(function(w)
		return wordTier[w] == 2
	end)
end

-- Ambil bucket mentah untuk awalan panjang 1, 2, 3, 4, hingga 6+ huruf
local function getRawBucket(prefix)
	if #prefix <= MAX_INDEX_PREFIX_LEN then
		return prefixIndex[prefix] or {}
	end
	local base = prefixIndex[string.sub(prefix, 1, MAX_INDEX_PREFIX_LEN)]
	if not base then
		return {}
	end
	local narrowed = {}
	for _, w in ipairs(base) do
		if startsWith(w, prefix) then
			narrowed[#narrowed + 1] = w
		end
	end
	return narrowed
end

-- Filter kandidat dengan dukungan Tier, Tidak-Baku Guard, Filter Akhiran, dan #word > #prefix
local function getCandidates(prefix, opts)
	opts = opts or {}
	prefix = prefix:lower()
	local bucket = getRawBucket(prefix)
	if #bucket == 0 then
		return {}
	end

	local prefixLen = #prefix
	local maxTier = opts.maxTier or (useExtendedDict and 2 or 1)
	local allowSuspicious = opts.allowSuspicious == true
	local allowTidakBaku = opts.allowTidakBaku == true or (not blockTidakBaku)
	local useFilter = (not opts.ignoreFilter) and hasActiveFilter()
	local tempSkip = opts.tempSkip or {}

	local matched = {}
	local fallback = {}

	for _, word in ipairs(bucket) do
		-- Harus lebih panjang dari awalan supaya ada huruf sisa yang diketik!
		if #word > prefixLen and not usedWords[word] and not rejectedBlacklist[word] and not tempSkip[word] then
			if allowTidakBaku or not tidakBakuSet[word] then
				local tier = wordTier[word] or 2
				if tier <= maxTier then
					if allowSuspicious or validKbbiWords[word] then
						if useFilter then
							if matchesSuffixFilter(word) then
								matched[#matched + 1] = word
							else
								fallback[#fallback + 1] = word
							end
						else
							matched[#matched + 1] = word
						end
					end
				end
			end
		end
	end

	if useFilter then
		return matched, fallback
	end
	return matched, {}
end

-- Evaluasi bobot trap terkalibrasi khusus untuk 1 Huruf vs 2/3/4 Huruf!
local function evalTrapBonus(optsCount, scale, chainLen)
	if chainLen == 1 then
		-- Skala khusus 1 huruf (total kata per huruf A-Z berkisar 8..6000)
		if optsCount == 0 then
			return 350 * scale
		elseif optsCount <= 35 then
			return 265 * scale -- Q, X (sangat mematikan di mode 1 huruf!)
		elseif optsCount <= 140 then
			return 190 * scale -- Z, Y
		elseif optsCount <= 350 then
			return 125 * scale -- V, W
		elseif optsCount <= 700 then
			return 65 * scale  -- F, U, O, E, N
		elseif optsCount > 2500 then
			return -45 * scale -- Hindari huruf super mudah (P, K, M, B, S, T, A)
		end
		return 0
	end

	-- Skala khusus 2, 3, dan 4 huruf
	if optsCount == 0 then
		return 320 * scale
	elseif optsCount <= 2 then
		return 205 * scale
	elseif optsCount <= 5 then
		return 135 * scale
	elseif optsCount <= 12 then
		return 80 * scale
	elseif optsCount <= 30 then
		return 36 * scale
	elseif optsCount <= 80 then
		return 12 * scale
	elseif optsCount > 1500 then
		return -18 * scale
	end
	return 0
end

-- 2-Ply Mini-Lookahead: cek jika 1..5 kemungkinan balasan lawan justru aman bagi kita!
local function evalTwoPlySafety(targetSuffix, targetLen)
	if not enableLookahead or #targetSuffix == 0 then
		return 0
	end
	local bucket = getRawBucket(targetSuffix)
	if #bucket == 0 then
		return 45 -- Tidak ada balasan sama sekali -> kemenangan bersih!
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
		return 45
	end
	return (safeReplies * 8) - (dangerousReplies * 16)
end

-- Mesin Penilaian Kata Adaptif 1 / 2 / 3 / 4 Huruf (Multi-Strategi + Real-Time Counter + 2-Ply)
local function scoreWord(word, strategy, prefixLen)
	strategy = strategy or currentStrategy
	local targetLen = resolveTargetChainLen(prefixLen)
	local score = 0
	local len = #word
	local tier = wordTier[word] or 2
	local isCommon = commonWordSet[word] == true
	local isValid = validKbbiWords[word] == true

	-- Kualitas & validitas kamus
	if tier == 1 then
		score = score + 65
	else
		score = score + 12
	end
	if isCommon then
		score = score + 32
	end
	if isValid then
		score = score + 22
	end
	if tidakBakuSet[word] then
		score = score - 140
	end

	-- Hitung sisa opsi lawan secara real-time sesuai panjang akhiran target (1H, 2H, 3H, atau 4H!)
	local primarySuffix = getSuffix(word, targetLen):lower()
	local primaryOpts = countOptionsForPrefix(primarySuffix)

	-- Akhiran sekunder sebagai cadangan lintas mode game (mis. game 1H/2H/3H campuran)
	local secLen = targetLen == 1 and 2 or (targetLen - 1)
	local secSuffix = getSuffix(word, secLen):lower()
	local secOpts = countOptionsForPrefix(secSuffix)

	if strategy == "Safe / Anti-Reject" then
		if tier == 1 then
			score = score + 70
		end
		if isCommon then
			score = score + 85
		end
		if len >= 4 and len <= 8 then
			score = score + 45
		elseif len >= 3 and len <= 10 then
			score = score + 25
		elseif len >= 12 then
			score = score - 18
		end
		if not word:match("[qwxz]") then
			score = score + 18
		end
		score = score + evalTrapBonus(primaryOpts, 0.25, targetLen)
		return score
	end

	if strategy == "Kata Panjang (Max Skor)" then
		if len >= 10 and len <= 18 then
			score = score + len * 14
		elseif len > 18 then
			score = score + 240 + (len - 18) * 5
		else
			score = score + len * 6
		end
		score = score + evalTrapBonus(primaryOpts, 0.45, targetLen)
		return score
	end

	if strategy == "Killer / Trap Lawan" then
		local secWeight = (targetLen == 1) and 0.10 or 0.30
		score = score + evalTrapBonus(primaryOpts, 1.15, targetLen)
		score = score + evalTrapBonus(secOpts, secWeight, secLen)
		if primaryOpts >= 1 and primaryOpts <= 5 then
			score = score + evalTwoPlySafety(primarySuffix, targetLen)
		end
		if len >= 5 and len <= 10 then
			score = score + 12
		end
		return score
	end

	-- Default: Balanced (Rekomendasi)
	if len >= 5 and len <= 9 then
		score = score + 24
	elseif len >= 10 and len <= 13 then
		score = score + 16
	elseif len >= 4 and len < 5 then
		score = score + 14
	elseif len >= 14 then
		score = score + 6
	else
		score = score - 12
	end

	local secWeight = (targetLen == 1) and 0.08 or 0.24
	score = score + evalTrapBonus(primaryOpts, 0.85, targetLen)
	score = score + evalTrapBonus(secOpts, secWeight, secLen)
	if primaryOpts >= 1 and primaryOpts <= 4 then
		score = score + evalTwoPlySafety(primarySuffix, targetLen)
	end

	return score
end

-- Pilih kata terbaik dengan stratified sampling merata di seluruh alfabet + prioritas Gold
local function pickBestWord(candidates, strategy, prefixLen)
	local total = #candidates
	if total == 0 then
		return nil, 0
	end

	strategy = strategy or currentStrategy
	if strategy == "Fast (Tercepat)" then
		local pool = {}
		local lim = math.min(total, 60)
		for i = 1, lim do
			local w = candidates[i]
			if wordTier[w] == 1 and validKbbiWords[w] then
				pool[#pool + 1] = w
				if #pool >= 12 then
					break
				end
			end
		end
		if #pool > 0 then
			local chosen = pool[math.random(1, #pool)]
			return chosen, scoreWord(chosen, strategy, prefixLen)
		end
		return candidates[1], scoreWord(candidates[1], strategy, prefixLen)
	end

	local maxEval = 500
	local bestWords = {}
	local bestScore = -math.huge

	local function evaluate(w)
		local s = scoreWord(w, strategy, prefixLen)
		if s > bestScore then
			bestScore = s
			bestWords = { w }
		elseif s == bestScore and #bestWords < 8 then
			bestWords[#bestWords + 1] = w
		end
	end

	if total <= maxEval then
		for i = 1, total do
			evaluate(candidates[i])
		end
	else
		-- Stratified sampling merata di seluruh bucket (mencakup seluruh variasi alfabet)
		local step = total / maxEval
		local offset = math.random() * step
		for k = 0, maxEval - 1 do
			local idx = math.floor(1 + offset + k * step)
			if idx > total then
				idx = total
			end
			evaluate(candidates[idx])
		end
	end

	if #bestWords == 0 then
		return candidates[1], 0
	end
	local picked = bestWords[math.random(1, #bestWords)]
	return picked, bestScore
end

-- Sistem Anti-Bengong 5 Level (Menjaga kecocokan penuh awalan 1, 2, 3, maupun 4 huruf!)
local function findBestWordForExactPrefix(prefix, tempSkip)
	prefix = prefix:lower()
	local prefixLen = #prefix
	local hasFilter = hasActiveFilter()

	-- Level 1: KBBI Gold (Tier 1) + Filter Akhiran aktif (jika ada) + Anti Tidak-Baku
	local cands1 = getCandidates(prefix, {
		maxTier = 1,
		ignoreFilter = false,
		allowSuspicious = false,
		allowTidakBaku = false,
		tempSkip = tempSkip,
	})
	if #cands1 > 0 then
		local w, sc = pickBestWord(cands1, currentStrategy, prefixLen)
		return w, prefix, 1, sc
	end

	-- Level 2: KBBI Gold (Tier 1), abaikan filter akhiran jika sebelumnya aktif
	if hasFilter then
		local cands2 = getCandidates(prefix, {
			maxTier = 1,
			ignoreFilter = true,
			allowSuspicious = false,
			allowTidakBaku = false,
			tempSkip = tempSkip,
		})
		if #cands2 > 0 then
			local w, sc = pickBestWord(cands2, currentStrategy, prefixLen)
			return w, prefix, 2, sc
		end
	end

	-- Level 3: Perluas ke KBBI Extended (Tier 2) jika aktif (tetap hindari usedWords & blacklist)
	if useExtendedDict then
		local cands3 = getCandidates(prefix, {
			maxTier = 2,
			ignoreFilter = false,
			allowSuspicious = false,
			allowTidakBaku = false,
			tempSkip = tempSkip,
		})
		if #cands3 == 0 and hasFilter then
			cands3 = getCandidates(prefix, {
				maxTier = 2,
				ignoreFilter = true,
				allowSuspicious = false,
				allowTidakBaku = false,
				tempSkip = tempSkip,
			})
		end
		if #cands3 > 0 then
			local w, sc = pickBestWord(cands3, currentStrategy, prefixLen)
			return w, prefix, 3, sc
		end
	end

	-- Level 4: Relaksasi penuh (izinkan kata langka/non-standar, tetap hindari blacklist server)
	local cands4 = getCandidates(prefix, {
		maxTier = 2,
		ignoreFilter = true,
		allowSuspicious = true,
		allowTidakBaku = true,
		tempSkip = tempSkip,
	})
	if #cands4 > 0 then
		local w, sc = pickBestWord(cands4, currentStrategy, prefixLen)
		return w, prefix, 4, sc
	end

	-- Level 5: Kata Darurat KBBI + Auto-reset usedWords khusus prefix ini (TANPA menghapus blacklist!)
	local firstChar = string.sub(prefix, 1, 1)
	local emergencyList = EMERGENCY_WORDS[firstChar] or {}
	for _, w in ipairs(emergencyList) do
		if #w > prefixLen and startsWith(w, prefix) and not rejectedBlacklist[w] and not tempSkip[w] then
			usedWords[w] = nil
			return w, prefix, 5, 50
		end
	end

	local bucket = getRawBucket(prefix)
	local resetCnt = 0
	for _, w in ipairs(bucket) do
		if usedWords[w] and not rejectedBlacklist[w] and #w > prefixLen then
			usedWords[w] = nil
			usedCount = math.max(0, usedCount - 1)
			adjustPrefixCounters(w, 1)
			resetCnt = resetCnt + 1
		end
	end
	if resetCnt > 0 then
		safeSetDesc(statusUI.paragStatus, "Auto-reset " .. resetCnt .. " kata terpakai untuk: " .. prefix:upper())
		local retryCands = getCandidates(prefix, {
			maxTier = 2,
			ignoreFilter = true,
			allowSuspicious = true,
			allowTidakBaku = true,
			tempSkip = tempSkip,
		})
		if #retryCands > 0 then
			local w, sc = pickBestWord(retryCands, currentStrategy, prefixLen)
			return w, prefix, 5, sc
		end
	end

	return nil, nil, 0, 0
end

local function findBestWord(prefix, tempSkip)
	prefix = prefix:lower():gsub("[^a-z]", "")
	if #prefix == 0 then
		return nil, nil, 0, 0
	end

	-- Selalu utamakan kecocokan PENUH awalan (1, 2, 3, maupun 4 huruf!)
	local w, matched, lvl, sc = findBestWordForExactPrefix(prefix, tempSkip)
	if w then
		return w, matched, lvl, sc
	end

	-- Hanya jika awalan >= 5 huruf dan benar-benar 0 hasil di seluruh KBBI, potong bertahap sebagai fallback
	if #prefix >= 5 then
		for len = #prefix - 1, 1, -1 do
			local sub = string.sub(prefix, 1, len)
			local w2, m2, l2, s2 = findBestWordForExactPrefix(sub, tempSkip)
			if w2 then
				return w2, m2, l2, s2
			end
		end
	end

	return nil, nil, 0, 0
end

-- Virtual Keyboard Helpers (Humanized & Error-Safe)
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

local function pressChar(ch)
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

local function pressBackspaces(count)
	if count <= 0 then
		return
	end
	for _ = 1, count do
		if not isAlive then
			break
		end
		pcall(function()
			VirtualInputManager:SendKeyEvent(true, Enum.KeyCode.Backspace, false, game)
			task.wait(0.01)
			VirtualInputManager:SendKeyEvent(false, Enum.KeyCode.Backspace, false, game)
		end)
		task.wait(0.012)
	end
	task.wait(0.05)
end

local function pressEnter()
	pcall(function()
		VirtualInputManager:SendKeyEvent(true, Enum.KeyCode.Return, false, game)
		task.wait(0.012)
		VirtualInputManager:SendKeyEvent(false, Enum.KeyCode.Return, false, game)
	end)
end

local function typeWord(word, prefix)
	local wLower = word:lower()
	local pLower = (prefix or ""):lower()
	local remainder = wLower
	if #pLower > 0 and startsWith(wLower, pLower) then
		remainder = string.sub(wLower, #pLower + 1)
	end

	if #remainder == 0 then
		return 0, ""
	end

	local count = 0
	for i = 1, #remainder do
		if stopRequested or not isAlive then
			break
		end
		local ch = string.sub(remainder, i, i)
		if pressChar(ch) then
			count = count + 1
		end
		local delay = getTypingTimings()
		task.wait(delay)
	end
	return count, remainder
end

-- GUI Scanner Helpers (Anti-RichText, ScreenGui.Enabled, TextScaled support, Ignore WindUI)
local function shouldIgnoreScreenGui(gui)
	if not gui or not gui:IsA("ScreenGui") then
		return true
	end
	if gui.Enabled == false then
		return true
	end
	local name = gui.Name or ""
	for _, prefix in ipairs(IGNORED_SCREEN_GUI_PREFIXES) do
		if startsWith(name, prefix) then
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
		if obj:IsA("TextLabel") or obj:IsA("TextButton") then
			results[#results + 1] = obj
		end
	end
	return results
end

-- Deteksi popup penolakan dan klasifikasi penyebabnya ("used" vs "invalid")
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

-- Catat kata yang baru saja dimainkan lawan jika muncul di HUD game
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

local function isValidPrefixCandidate(txt, strictFilter)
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
	if strictFilter and IGNORED_UI_WORDS[txt:upper()] then
		return false
	end
	return true
end

-- Deteksi awalan 1-4 (hingga 5) huruf dari PlayerGui (4 metode + RichText + TextScaled)
local function detectCurrentPrefix()
	local detected = nil
	local methodUsed = nil

	for _, gui in ipairs(PlayerGui:GetChildren()) do
		if not shouldIgnoreScreenGui(gui) then
			local textObjs = getTextObjects(gui)
			scanOpponentWords(textObjs)
			local anchorObj = nil

			-- Method 1: Cari "hurufnya adalah ..." / "kata dimulai dengan ..."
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
						found = txt:match("%s(%a+)%s*$")
						if isValidPrefixCandidate(found, false) then
							detected = found:upper()
							methodUsed = "Method 1 (Anchor Tail)"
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

			-- Method 4: Fallback huruf kapital besar (1-4 huruf, TextSize >= 30 / TextScaled, disaring tombol UI)
			if not detected then
				for _, obj in ipairs(textObjs) do
					if isGuiVisible(obj) then
						local txt = getCleanText(obj)
						if txt:match("^%u+$") and #txt >= 1 and #txt <= 4 and not IGNORED_UI_WORDS[txt] then
							local isLarge = (obj.TextSize and obj.TextSize >= 30)
								or (obj.TextScaled and obj.AbsoluteSize and obj.AbsoluteSize.Y >= 36)
							if isLarge then
								detected = txt
								methodUsed = "Method 4 (Large Caps)"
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
-- MULTI-MIRROR ZERO-FAIL KBBI DATABASE LOADER
-- ============================================================================
local function addWord(word, tier)
	if type(word) ~= "string" then
		return false
	end
	word = word:lower():match("^%s*(.-)%s*$") or ""
	if #word >= 2 and #word <= 24 and word:match("^[a-z]+$") then
		local existingTier = wordTier[word]
		if not existingTier then
			wordTier[word] = tier
			allWords[#allWords + 1] = word
			if tier == 1 then
				goldWordCount = goldWordCount + 1
			else
				extendedWordCount = extendedWordCount + 1
			end
			return true
		elseif tier < existingTier then
			wordTier[word] = tier
			goldWordCount = goldWordCount + 1
			extendedWordCount = math.max(0, extendedWordCount - 1)
		end
	end
	return false
end

local function ingestWordList(body, tier)
	local added = 0
	local lines = 0
	for line in body:gmatch("[^\r\n]+") do
		if addWord(line, tier) then
			added = added + 1
		end
		lines = lines + 1
		if lines % 25000 == 0 then
			task.wait()
		end
	end
	return added
end

local function ingestCommonList(body, promoteToGold)
	local count = 0
	local lines = 0
	for line in body:gmatch("[^\r\n]+") do
		local w = line:lower():match("^%s*(.-)%s*$") or ""
		if #w >= 2 and w:match("^[a-z]+$") then
			if wordTier[w] then
				if not commonWordSet[w] then
					commonWordSet[w] = true
					count = count + 1
				end
				if promoteToGold and wordTier[w] > 1 then
					addWord(w, 1)
				end
			end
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
		local w = line:lower():match("^%s*(.-)%s*$") or ""
		if #w >= 2 and w:match("^[a-z]+$") and not tidakBakuSet[w] then
			tidakBakuSet[w] = true
			count = count + 1
		end
	end
	return count
end

local function ingestBakuCsv(body)
	-- Format prodhokter/kata-baku-tidak-baku.csv -> salah;benar
	local bakuAdded = 0
	local tidakAdded = 0
	local resmiMap = {}

	for line in body:gmatch("[^\r\n]+") do
		local trimmed = line:match("^%s*(.-)%s*$") or ""
		if #trimmed > 2 and not startsWith(trimmed:lower(), "salah;") then
			local salah, benar = trimmed:match("^([^;]+);([^;]+)")
			if salah and benar then
				salah = salah:lower():match("^%s*(.-)%s*$") or ""
				benar = benar:lower():match("^%s*(.-)%s*$") or ""
				if #benar >= 2 and benar:match("^[a-z]+$") then
					resmiMap[benar] = true
					addWord(benar, 1)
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
	-- Pastikan kata yang resmi baku tidak masuk tidakBakuSet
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

	-- LAYER 1: Coba Database 3-Tier Teroptimasi (prodhokter + damzaky) dari repo user / cache
	safeSetDesc(statusUI.paragStatus, "Memuat Database KBBI 3-Tier (Gold + Extended)...")
	local goldUrls = {}
	local extUrls = {}
	local comUrls = {}
	local tbUrls = {}
	for _, base in ipairs(PRIMARY_DB_BASES) do
		goldUrls[#goldUrls + 1] = base .. "/kbbi_gold.txt"
		extUrls[#extUrls + 1] = base .. "/kbbi_extended.txt"
		comUrls[#comUrls + 1] = base .. "/kbbi_common.txt"
		tbUrls[#tbUrls + 1] = base .. "/kbbi_tidak_baku.txt"
	end

	local okGold, bodyGold, goldSrc = fetchWithCache("kbbi_gold.txt", goldUrls, bypassCache)
	if okGold and bodyGold then
		ingestWordList(bodyGold, 1)
		loadedCustomDB = true
		sourceLabel = (goldSrc == "cache") and "Cache Lokal (DB 3-Tier)" or ("GitHub " .. REPO_OWNER .. "/" .. REPO_NAME)

		local okExt, bodyExt = fetchWithCache("kbbi_extended.txt", extUrls, bypassCache)
		if okExt and bodyExt then
			ingestWordList(bodyExt, 2)
		end

		local okCom, bodyCom = fetchWithCache("kbbi_common.txt", comUrls, bypassCache)
		if okCom and bodyCom then
			commonWordCount = ingestCommonList(bodyCom, false)
		end

		local okTb, bodyTb = fetchWithCache("kbbi_tidak_baku.txt", tbUrls, bypassCache)
		if okTb and bodyTb then
			tidakBakuCount = ingestTidakBakuList(bodyTb)
		end
	end

	-- LAYER 2: AUTOMATIC LIVE FALLBACK -> damzaky + prodhokter langsung (SELALU BERHASIL!)
	if not loadedCustomDB then
		safeSetDesc(statusUI.paragStatus, "Memuat KBBI langsung dari mirror damzaky + prodhokter...")

		local okMain, bodyMain, mainSrc = fetchWithCache("upstream_damzaky_main.txt", { UPSTREAM_MIRRORS.damzaky_main }, bypassCache)
		if okMain and bodyMain then
			ingestWordList(bodyMain, 1)
			sourceLabel = (mainSrc == "cache") and "Cache Lokal (damzaky + prodhokter)" or "Live Mirror (damzaky + prodhokter)"
		end

		safeSetDesc(statusUI.paragStatus, "Memuat kata populer & filter baku/tidak baku...")
		local okLeg, bodyLeg = fetchWithCache("upstream_damzaky_legacy.txt", { UPSTREAM_MIRRORS.damzaky_legacy }, bypassCache)
		if okLeg and bodyLeg then
			commonWordCount = ingestCommonList(bodyLeg, true)
		end

		local okBaku, bodyBaku = fetchWithCache("upstream_prodhokter_baku.csv", { UPSTREAM_MIRRORS.prodhokter_baku }, bypassCache)
		if okBaku and bodyBaku then
			local _, tbCnt = ingestBakuCsv(bodyBaku)
			tidakBakuCount = tidakBakuCount + tbCnt
		end
	end

	-- LAYER 3: Pastikan seluruh kata darurat A-Z selalu hadir di Tier 1 Gold
	for _, list in pairs(EMERGENCY_WORDS) do
		for _, w in ipairs(list) do
			addWord(w, 1)
			commonWordSet[w] = true
		end
	end

	-- Hitung ulang jumlah tidak baku final
	tidakBakuCount = 0
	for _ in pairs(tidakBakuSet) do
		tidakBakuCount = tidakBakuCount + 1
	end

	safeSetDesc(statusUI.paragStatus, "Membangun index awalan 1-4 huruf (" .. formatNumber(#allWords) .. " kata)...")
	buildIndex()

	dictLoaded = #allWords > 0
	isLoadingDict = false

	dictSourceSummary = string.format(
		"Total: %s kata KBBI unik\n• KBBI Gold (Tier 1): %s | Extended (Tier 2): %s\n• Kata Populer: %s | Tidak Baku Diblokir: %s\n• Cakupan Awalan: 1H=%d | 2H=%d | 3H=%s | 4H=%s\n• Sumber: %s",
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
		safeSetDesc(statusUI.paragStatus, "Siap! " .. formatNumber(#allWords) .. " kata KBBI aktif (" .. sourceLabel .. ").")
		notify("Database KBBI Siap!", formatNumber(#allWords) .. " kata | Awalan 1-4H aktif!", 4, "check")
	else
		safeSetDesc(statusUI.paragStatus, "Mode Offline: " .. formatNumber(#allWords) .. " kata darurat aktif.")
		notify("Mode Offline", "Koneksi internet terbatas, kata darurat aktif.", 4, "wifi-off")
	end
end

-- ============================================================================
-- CORE AUTO-TYPE ENGINE DENGAN MULTI-SIGNAL VERIFICATION
-- ============================================================================
local function forceReset()
	isTyping = false
	stopRequested = false
	typingStartTime = nil
	if typedCharCount > 0 then
		local cnt = typedCharCount
		typedCharCount = 0
		task.spawn(function()
			pressBackspaces(cnt)
		end)
	end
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

local function attemptTypeWord(word, prefix, expectedPrefixUpper)
	safeSetDesc(statusUI.paragStatus, "Mengetik: " .. word:upper())

	if typedCharCount > 0 then
		pressBackspaces(typedCharCount + 1)
		typedCharCount = 0
	end

	if startDelayMs > 0 then
		local waited = 0
		local targetSec = startDelayMs / 1000
		while waited < targetSec do
			if stopRequested or not isAlive then
				return "stopped", nil
			end
			task.wait(0.03)
			waited = waited + 0.03
		end
	end

	local count, remainder = typeWord(word, prefix)
	if stopRequested or not isAlive then
		typedCharCount = count
		return "stopped", nil
	end
	if count == 0 then
		return "rejected", "invalid"
	end

	typedCharCount = count
	task.wait(0.07)
	pressEnter()

	-- Multi-signal verification polling (maks ~0.60s)
	local pollDuration = 0.60
	local elapsed = 0
	local confirmedAccepted = false
	local sameEndingAsPrefix = expectedPrefixUpper
		and #expectedPrefixUpper > 0
		and getSuffix(word:lower(), #expectedPrefixUpper) == expectedPrefixUpper:lower()

	while elapsed < pollDuration do
		if stopRequested or not isAlive then
			return "stopped", nil
		end
		task.wait(0.05)
		elapsed = elapsed + 0.05

		-- Sinyal 1: Popup penolakan eksplisit dari game
		if autoRetryEnabled then
			local rejected, reason, rawMsg = detectRejectionPopup()
			if rejected then
				debugLog("Popup tolak (" .. tostring(reason) .. "): " .. tostring(rawMsg))
				task.wait(0.08)
				pressBackspaces(typedCharCount + 2)
				typedCharCount = 0
				rejectedCount = rejectedCount + 1
				return "rejected", reason or "invalid"
			end
		end

		-- Sinyal 2: Prefix berubah/hilang (setelah 0.25s + cek ulang popup penolakan)
		if expectedPrefixUpper and elapsed >= 0.25 then
			local nowPrefix = detectCurrentPrefix()
			if nowPrefix ~= expectedPrefixUpper then
				local lateRej, lateReason = detectRejectionPopup()
				if autoRetryEnabled and lateRej then
					task.wait(0.08)
					pressBackspaces(typedCharCount + 2)
					typedCharCount = 0
					rejectedCount = rejectedCount + 1
					return "rejected", lateReason or "invalid"
				end
				confirmedAccepted = true
				break
			end
		end

		-- Sinyal 3: TextBox fokus kosong setelah Enter -> diterima!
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
			if tbLower:find(remainder, 1, true) or tbLower:find(word:lower(), 1, true) then
				debugLog("Silent reject (TextBox masih terisi): " .. word)
				pressBackspaces(typedCharCount + 2)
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
				pressBackspaces(typedCharCount + 2)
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

	if isTyping then
		stopRequested = true
		local waited = 0
		repeat
			task.wait(0.05)
			waited = waited + 0.05
		until not isTyping or waited > 4
		if isTyping then
			forceReset()
		end
	end

	isTyping = true
	stopRequested = false
	lastTurnSucceeded = false
	typingStartTime = tick()

	local expectedPrefixUpper = prefix:upper()
	local prefixLen = #prefix

	task.spawn(function()
		local attempts = 0
		local succeeded = false
		local tempSkip = {}

		while attempts < maxRetries and not stopRequested and isAlive do
			attempts = attempts + 1

			local word, matchedPrefix, level, score
			if attempts == 1 and explicitWord and #explicitWord > prefixLen then
				word = explicitWord:lower()
				matchedPrefix = prefix:lower()
				level = 0
				score = scoreWord(word, currentStrategy, prefixLen)
			else
				word, matchedPrefix, level, score = findBestWord(prefix, tempSkip)
			end

			if not word then
				safeSetDesc(statusUI.paragStatus, "Tidak ada kata tersedia untuk: " .. expectedPrefixUpper)
				break
			end

			tempSkip[word] = true

			local targetLen = resolveTargetChainLen(#(matchedPrefix or prefix))
			local targetSuf = getSuffix(word, targetLen):lower()
			local oppOpts = countOptionsForPrefix(targetSuf)
			local tierTag = (wordTier[word] == 1) and (commonWordSet[word] and "[GOLD+]" or "[GOLD]") or "[EXT]"
			local levelTag = level > 0 and ("L" .. level) or "Manual"
			local attemptNote = attempts > 1 and (" | Retry #" .. attempts) or ""

			safeSetDesc(
				statusUI.paragWords,
				word:upper() .. " " .. tierTag .. " (" .. levelTag .. ", Skor: " .. math.floor(score or 0) .. ")"
					.. "\nAwalan (" .. #(matchedPrefix or prefix) .. "H): " .. (matchedPrefix or prefix):upper() .. attemptNote
					.. "\nTarget Lawan (" .. targetLen .. "H '" .. targetSuf:upper() .. "'): " .. oppOpts .. " opsi (" .. getDifficultyLabel(oppOpts) .. ")"
			)

			local result, rejectReason = attemptTypeWord(word, matchedPrefix, expectedPrefixUpper)
			if result == "ok" then
				markWordUsed(word)
				lastTypedWord = word
				totalScore = totalScore + #word
				successCount = successCount + 1

				updateStatsDisplay(word, #(matchedPrefix or prefix))
				safeSetDesc(statusUI.paragStatus, "Berhasil: " .. word:upper())
				succeeded = true
				lastTurnSucceeded = true
				break
			elseif result == "rejected" then
				if rejectReason == "used" then
					markWordUsed(word)
					safeSetDesc(statusUI.paragStatus, "Sudah dipakai: " .. word:upper() .. " -> cari kata lain...")
				else
					markWordBlacklisted(word)
					safeSetDesc(statusUI.paragStatus, "Ditolak: " .. word:upper() .. " (di-blacklist) -> retry...")
				end
				updateStatsDisplay(lastTypedWord, prefixLen)
				task.wait(0.20)
			elseif result == "stopped" then
				safeSetDesc(statusUI.paragStatus, "Pengetikan dihentikan.")
				break
			end
		end

		if not succeeded and not stopRequested and isAlive then
			safeSetDesc(statusUI.paragStatus, "Menyerah setelah " .. attempts .. " percobaan untuk: " .. expectedPrefixUpper)
		end

		isTyping = false
		stopRequested = false
		typingStartTime = nil
	end)
end

-- ============================================================================
-- WINDUI INTERFACE (100% Open Source & Free)
-- ============================================================================
local Window = WindUI:CreateWindow({
	Title = "Sambung Kata Smart AI",
	Author = "Open Source • KBBI 1-4 Huruf",
	Folder = "SambungKata_OpenSource",
	Icon = "book-open",
	Theme = "Dark",
	Size = UDim2.fromOffset(590, 450),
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
		Desc = "Menyiapkan database KBBI...",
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
		Desc = "Langsung mengetik & mengirim kata terbaik saat awalan terdeteksi.",
		Value = true,
		Callback = function(v)
			autoTypeEnabled = v
			safeSetDesc(statusUI.paragStatus, v and "Auto Type aktif." or "Auto Type dimatikan (mode saran saja).")
		end,
	})

	EngineSection:Toggle({
		Title = "Auto Retry Kata Ditolak",
		Desc = "Otomatis hapus, klasifikasi (terpakai/invalid), dan coba kata lain.",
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
		Desc = "Otomatis hindari 1.270+ ejaan tidak baku (praktek, apotik, resiko, dll).",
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
		Desc = "Hanya aktifkan jika UI game tidak terdeteksi otomatis (default: mati).",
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
		Desc = "Tes apakah awalan 1-4 huruf di layar terbaca & cek jumlah kata tersedia.",
		Icon = "search",
		Callback = function()
			local det, method = detectCurrentPrefix()
			if det and det ~= "" then
				local avail = countOptionsForPrefix(det:lower())
				safeSetDesc(statusUI.paragDetect, "Terdeteksi (" .. #det .. "H): " .. det .. " via " .. tostring(method) .. "\nKata tersedia: " .. formatNumber(avail))
				notify("Deteksi Berhasil", "Awalan " .. det .. " (" .. #det .. " huruf) -> " .. formatNumber(avail) .. " kata", 3, "check")
			else
				notify("Deteksi Kosong", "Belum ada label awalan aktif di layar.", 3, "circle-alert")
			end
		end,
	})

	ControlSection:Button({
		Title = "Stop Typing",
		Desc = "Hentikan paksa proses mengetik saat ini.",
		Icon = "square",
		Callback = function()
			stopRequested = true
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
					pressBackspaces(cnt)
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
		Title = "Kecerdasan Pemilihan Kata (1-4 Huruf)",
		Opened = true,
	})

	ModeSection:Dropdown({
		Title = "Mode Strategi AI",
		Desc = "Atur prioritas AI: seimbang, jebak lawan, paling aman, atau skor panjang.",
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
		Desc = "Auto menyesuaikan jebakan dengan awalan 1H, 2H, 3H, atau 4H dari game!",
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
		Desc = "Cek potensi balasan lawan saat opsi lawan <= 5 agar tidak menjebak diri sendiri.",
		Value = true,
		Callback = function(v)
			enableLookahead = v
		end,
	})

	ModeSection:Paragraph({
		Title = "Cara Kerja Smart AI 1-4 Huruf",
		Desc = "• Awalan 1H (mis. K): optimasi akhiran 1 huruf langka (X, Q, Z, V, F)\n"
			.. "• Awalan 2H (mis. NG): hitung sisa opsi 2 huruf lawan secara real-time\n"
			.. "• Awalan 3H (mis. STR): target akhiran 3 huruf (EKS, OID, ISM, dll)\n"
			.. "• Awalan 4H (mis. PENG): cari kata skakmat (0 opsi lawan di KBBI!)\n\n"
			.. "Anti-Bengong 5 Level: Gold+Filter -> Gold -> Extended -> Relaksasi -> Emergency.",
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
		Desc = "Ketik awalan 1-4 huruf (mis: K, NG, STR, PENG) untuk melihat top 12 kata terbaik.",
	})

	SearchSection:Input({
		Title = "Cari berdasarkan Awalan (1-4+ Huruf)",
		Placeholder = "Contoh: k, ng, str, peng...",
		Value = "",
		Callback = function(input)
			if not dictLoaded or type(input) ~= "string" then
				return
			end
			input = input:lower():gsub("[^a-z]", "")
			if #input < 1 then
				lastSearchBestWord = nil
				lastSearchPrefix = nil
				safeSetDesc(paragSearch, "Masukkan minimal 1 huruf.")
				return
			end

			local results = getCandidates(input, { maxTier = 1, ignoreFilter = false, allowSuspicious = false })
			if #results == 0 then
				results = getCandidates(input, { maxTier = 2, ignoreFilter = true, allowSuspicious = true })
			end
			if #results == 0 then
				lastSearchBestWord = nil
				lastSearchPrefix = nil
				safeSetDesc(paragSearch, "Tidak ditemukan kata KBBI untuk awalan: " .. input:upper())
				return
			end

			local pLen = #input
			local targetLen = resolveTargetChainLen(pLen)
			local scored = {}
			local total = #results
			local maxSample = math.min(total, 500)
			local step = total / maxSample
			for k = 0, maxSample - 1 do
				local idx = math.min(total, math.floor(1 + k * step))
				local w = results[idx]
				scored[#scored + 1] = { word = w, score = scoreWord(w, currentStrategy, pLen) }
			end
			table.sort(scored, function(a, b)
				return a.score > b.score
			end)

			lastSearchBestWord = scored[1] and scored[1].word or nil
			lastSearchPrefix = input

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
				"Awalan " .. pLen .. "H '" .. input:upper() .. "' -> " .. formatNumber(total) .. " kata tersedia:\n"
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
		Title = "Analisis Kata Mendalam (1H-4H)",
		Opened = true,
	})

	local paragAnalysis = AnalysisSection:Paragraph({
		Title = "Hasil Analisis",
		Desc = "Masukkan kata untuk cek status KBBI Gold/Baku & sisa opsi lawan 1H, 2H, 3H, 4H.",
	})

	AnalysisSection:Input({
		Title = "Analisis Kata",
		Placeholder = "Masukkan kata lengkap...",
		Value = "",
		Callback = function(input)
			if not dictLoaded or type(input) ~= "string" then
				return
			end
			input = input:lower():gsub("[^a-z]", "")
			if #input < 2 then
				return
			end
			local tier = wordTier[input]
			local dictLabel = tidakBakuSet[input] and "TIDAK BAKU (Auto-Hindari)"
				or (tier == 1 and (commonWordSet[input] and "KBBI Gold + Populer (Tier 1)" or "KBBI Gold Resmi (Tier 1)")
					or (tier == 2 and "KBBI Extended (Tier 2)" or "TIDAK ada di database"))
			local stateLabel = rejectedBlacklist[input] and "DI-BLACKLIST"
				or (usedWords[input] and "SUDAH DIPAKAI" or "TERSEDIA")
			local sc = tier and math.floor(scoreWord(input, currentStrategy, 2)) or 0

			local s1, s2 = getSuffix(input, 1), getSuffix(input, 2)
			local s3, s4 = getSuffix(input, 3), getSuffix(input, 4)
			local o1, o2 = countOptionsForPrefix(s1), countOptionsForPrefix(s2)
			local o3, o4 = countOptionsForPrefix(s3), countOptionsForPrefix(s4)

			safeSetDesc(
				paragAnalysis,
				"Kata: " .. input:upper() .. " (" .. #input .. " huruf) | " .. stateLabel
					.. "\nDatabase: " .. dictLabel .. " | Skor: " .. sc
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

-- TAB 4: PENGATURAN & INFO
do
	local SettingsTab = Window:Tab({
		Title = "Pengaturan",
		Icon = "settings",
		Border = true,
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
		Desc = "Cetak log deteksi awalan, kata lawan, dan retry di konsol F9.",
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

-- Pilih tab Utama saat awal dibuka
pcall(function()
	MainTab:Select()
end)

-- Cleanup hook saat Window dihancurkan atau script dijalankan ulang
local function cleanup()
	if not isAlive then
		return
	end
	isAlive = false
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
			safeSetDesc(statusUI.paragStatus, "Watchdog: pengetikan macet > " .. WATCHDOG_TIMEOUT .. "d, reset paksa!")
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

			-- Prediksi fallback opsional (DEFAULT MATI agar tidak mengetik saat giliran lawan!)
			if not shouldTrigger and predictFallbackEnabled and not detected and lastTypedWord and (now - lastDetectTime) > 3.5 then
				local targetLen = resolveTargetChainLen(2)
				local predicted = getSuffix(lastTypedWord, targetLen):upper()
				if predicted ~= lastDetectedPrefix then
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
						safeSetDesc(statusUI.paragStatus, "Loop timeout, direset otomatis.")
					end

					task.wait(0.45)
					if lastTurnSucceeded then
						lastDetectedPrefix = ""
						lastDetectTime = 0
					else
						lastDetectTime = tick()
					end
				else
					-- Mode saran saja (tampilkan kata terbaik tanpa mengetik)
					local w, matchedP, lvl, sc = findBestWord(detected:lower())
					if w then
						local tLen = resolveTargetChainLen(#(matchedP or detected))
						local suf = getSuffix(w, tLen):lower()
						local opp = countOptionsForPrefix(suf)
						local tag = (wordTier[w] == 1) and (commonWordSet[w] and "[GOLD+]" or "[GOLD]") or "[EXT]"
						safeSetDesc(
							statusUI.paragWords,
							"Saran: " .. w:upper() .. " " .. tag .. " (L" .. lvl .. ", Skor " .. math.floor(sc or 0) .. ")"
								.. "\nLawan (" .. tLen .. "H '" .. suf:upper() .. "'): " .. opp .. " opsi (" .. getDifficultyLabel(opp) .. ")"
						)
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
