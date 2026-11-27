-- Iron Banner (notes/24-efekty-runiczne.md): sojusznicy w strefie dostaja mniej obrazen.
-- Strefa co sekunde odswieza wpis w BANNERS.guard; tu tylko skalujemy przychodzace obrazenia.

local function reduce(value, percent)
	-- znak zostaje taki, jak przyszedl z silnika
	if value >= 0 then
		return math.floor(value * (100 - percent) / 100)
	end
	return -math.floor(-value * (100 - percent) / 100)
end

local guard = CreatureEvent("IronBannerGuard")

function guard.onHealthChange(creature, attacker, primaryDamage, primaryType, secondaryDamage, secondaryType, origin)
	local percent = BANNERS and BANNERS.guardPercent(creature:getId()) or 0
	if percent > 0 then
		if primaryType ~= COMBAT_HEALING then
			primaryDamage = reduce(primaryDamage, percent)
		end
		if secondaryType ~= COMBAT_HEALING then
			secondaryDamage = reduce(secondaryDamage, percent)
		end
	end
	return primaryDamage, primaryType, secondaryDamage, secondaryType
end

guard:register()

local login = CreatureEvent("IronBannerGuardLogin")

function login.onLogin(player)
	player:registerEvent("IronBannerGuard")
	return true
end

login:register()
