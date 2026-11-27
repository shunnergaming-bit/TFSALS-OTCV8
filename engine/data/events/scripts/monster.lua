function Monster:onDropLoot(corpse)
	if hasEvent.onDropLoot then
		Event.onDropLoot(self, corpse)
	end
end

function Monster:onSpawn(position, startup, artificial)
	-- Hak czarow profesji (trafienia gracza i jego totemow) - lib/core/profession_spells.lua.
	if PROFESSION_SPELLS then
		PROFESSION_SPELLS.onMonsterSpawn(self)
	end
	if hasEvent.onSpawn then
		return Event.onSpawn(self, position, startup, artificial)
	end
	return true
end
