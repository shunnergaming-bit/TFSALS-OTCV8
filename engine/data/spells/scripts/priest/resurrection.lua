-- Resurrection (Seraph, id 2510) - klik w dusze czlonka druzyny (smiertelny cios zostawia go na 4 s
-- jako dusze, gdy w poblizu jest Priest z tym czarem): wstaje na miejscu z procentem zycia i many,
-- swiatlo rani wrogow wokol. Bez ladowania (okno ma tylko 4 s).
-- mana="0" i krotki cooldown w spells.xml: 100 many i 120 s schodza po udanym wskrzeszeniu.
function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	return PRIEST.castOnAlly(player, "Resurrection", 100, 120000, PRIEST.resurrect, true)
end
