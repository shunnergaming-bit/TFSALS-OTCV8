-- Grand Hierophant (Hierophant, id 2312) - ostateczny buff: wiecej sigili i totemow, znak przy kazdym czarze (1 s).
-- Logika i liczby: TEMPLAR.casts[2312] i TEMPLAR.values[2312] (lib/core/spells_templar.lua).
function onCastSpell(creature, variant)
	return TEMPLAR.cast(creature, variant, 2312)
end
