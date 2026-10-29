--!strict
-- Number and time formatting shared by all UI.

local Format = {}

-- goes up to 1e63 so numbers stay readable as new zones keep multiplying everything
local SUFFIXES = { "", "K", "M", "B", "T", "Qa", "Qi", "Sx", "Sp", "Oc", "No", "Dc", "Ud", "Dd", "Td", "Qad", "Qid", "Sxd", "Spd", "Ocd", "Nod", "Vg" }

-- 1234 -> "1.23K", 999 -> "999", 15300000 -> "15.3M"
function Format.Abbreviate(n: number): string
	if n ~= n or n == math.huge or n == -math.huge then
		return "0"
	end
	local sign = n < 0 and "-" or ""
	n = math.abs(n)
	if n < 1000 then
		return sign .. tostring(math.floor(n))
	end
	local tier = math.min(math.floor(math.log10(n) / 3), #SUFFIXES - 1)
	local scaled = n / 10 ^ (tier * 3) + 1e-9 -- epsilon so 2.3 doesn't floor to 2.29
	local text
	if scaled >= 100 then
		text = string.format("%d", math.floor(scaled))
	elseif scaled >= 10 then
		text = string.format("%.1f", math.floor(scaled * 10) / 10)
	else
		text = string.format("%.2f", math.floor(scaled * 100) / 100)
	end
	if text:find(".", 1, true) then
		text = text:gsub("0+$", ""):gsub("%.$", "") -- "1.50" -> "1.5", "10.0" -> "10"
	end
	return sign .. text .. SUFFIXES[tier + 1]
end

function Format.Cash(n: number): string
	return "$" .. Format.Abbreviate(n)
end

-- Cash per second: keeps one decimal for small rates so $1.5/s doesn't show as $1/s.
function Format.Rate(n: number): string
	if n < 100 and n ~= math.floor(n) then
		local text = string.format("%.1f", math.floor(n * 10 + 1e-6) / 10):gsub("%.0$", "")
		return "$" .. text .. "/s"
	end
	return Format.Cash(n) .. "/s"
end

-- 1234567 -> "1,234,567"
function Format.Commas(n: number): string
	local s = tostring(math.floor(n))
	local formatted = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	return (formatted:gsub("^,", ""):gsub("^%-,", "-"))
end

-- 75 -> "1:15", 3725 -> "1:02:05"
function Format.Clock(seconds: number): string
	seconds = math.max(0, math.floor(seconds))
	local h = math.floor(seconds / 3600)
	local m = math.floor(seconds % 3600 / 60)
	local s = seconds % 60
	if h > 0 then
		return string.format("%d:%02d:%02d", h, m, s)
	end
	return string.format("%d:%02d", m, s)
end

-- Fruit weight: "0.94 kg", "12.3 kg", "125 kg"
function Format.Kg(kg: number): string
	if kg >= 100 then
		return `{math.floor(kg + 0.5)} kg`
	elseif kg >= 10 then
		return string.format("%.1f kg", kg)
	end
	return string.format("%.2f kg", kg)
end

return Format
