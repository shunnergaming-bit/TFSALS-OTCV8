-- Hak czarow Witch (lib/core/spells_witch.lua). Haki obrazen, zabic i logowania sa wspolne
-- (creaturescripts/profession_spells.lua) - tu tylko jeden rejestrowany na konkretnych potworach:
--   WitchDeath - potwor, ktorego dotknela Witch, jej sluga, hex, Frost albo Decay (WITCH.watch):
--                zwloki, dusze Licha, Lord of the Dead, Profane Bloom, sprzatanie stanu.
-- (WitchHealReversal zniknal 24.11.2026 razem z czarem Despair.)

local death = CreatureEvent("WitchDeath")

function death.onDeath(creature)
	if WITCH then
		local ok, err = pcall(WITCH.onCreatureDeath, creature)
		if not ok then
			print("[WITCH] death: " .. tostring(err))
		end
	end
	return true
end

death:register()
