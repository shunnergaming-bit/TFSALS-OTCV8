-- Hak aur druzyny Guardiana (notes/28-czary-templar.md, lib/core/spells_templar.lua).
-- Wspolny hak ProfessionSpellsDamage wola onTakeDamage tylko modulu SAMEJ ofiary, a aury
-- Guardiana dzialaja na czlonkow party kazdej profesji. Dlatego ten hak nie jest rejestrowany
-- przy logowaniu: TEMPLAR.watch(creature) dopina go do czlonka druzyny, gdy ten wejdzie w zasieg
-- aury albo krotkiego czaru Guardiana (Refuge, Intervene, Divine Guardian, Unbreakable Faith).
-- Bez aktywnej ochrony hak niczego nie zmienia.

local guard = CreatureEvent("TemplarAllyGuard")

function guard.onHealthChange(creature, attacker, primaryDamage, primaryType, secondaryDamage, secondaryType, origin)
	if not TEMPLAR or not TEMPLAR.onAllyHealthChange then
		return primaryDamage, primaryType, secondaryDamage, secondaryType
	end
	local ok, p, pt, s, st = pcall(TEMPLAR.onAllyHealthChange, creature, attacker, primaryDamage, primaryType,
		secondaryDamage, secondaryType, origin)
	if not ok then
		print("[TEMPLAR] ally guard: " .. tostring(p))
		return primaryDamage, primaryType, secondaryDamage, secondaryType
	end
	return p, pt, s, st
end

guard:register()
