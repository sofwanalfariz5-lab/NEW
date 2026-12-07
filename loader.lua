--[[
    Sambung Kata Smart AI - Quick Loader (Open Source - Free)
    Otomatis memuat main.lua dari mirror repository utama.
]]

local URLS = {
	"https://raw.githubusercontent.com/sofwanalfariz5-lab/NEW/main/main.lua",
	"https://raw.githubusercontent.com/sofwanalfariz5-lab/sambung-kata/main/main.lua",
}

for _, url in ipairs(URLS) do
	local ok, body = pcall(function()
		return game:HttpGet(url)
	end)
	if ok and type(body) == "string" and #body > 100 and not body:lower():find("404: not found", 1, true) then
		local fn, err = loadstring(body)
		if fn then
			return fn()
		else
			warn("[SambungKata Loader] Compile error: " .. tostring(err))
		end
	end
end

warn("[SambungKata Loader] Gagal memuat main.lua dari semua mirror.")
