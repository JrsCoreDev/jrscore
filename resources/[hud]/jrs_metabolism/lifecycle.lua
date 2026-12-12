-- Shared lifecycle predicates; a creator/selector ped never owns an active metabolism session.
MetabolismLifecycle = {}
function MetabolismLifecycle.ready(state)
    return state ~= nil and state.jrsCharacterGate ~= true and state.jrsCharacterReady ~= false
        and (state.CharacterReady == true or state.jrsCharacterReady == true)
        and tonumber(state.CharacterId) ~= nil and tonumber(state.CharacterId) > 0
end
function MetabolismLifecycle.incapacitated(state)
    return state ~= nil and (state.jrsIncapacitated == true or state.isDead == true or state.dead == true or state.downed == true)
end
