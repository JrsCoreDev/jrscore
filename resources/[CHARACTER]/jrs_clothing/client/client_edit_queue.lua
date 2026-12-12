-- JRS clothing: queue adapter for the editor's native writes.
local Runtime = JRSClothing.Client
Runtime.ClothingEditorEpoch = 0
local queue = JRSClothing.NewEditQueue({
    spawn = Citizen.CreateThread,
    clock = GetGameTimer,
    wait = Wait,
    blocked = function() return GetGameTimer() < (tonumber(clotheitemBusyUntil) or 0) end,
    report = function(key, err)
        print(("^3[jrs_clothing] editor change '%s' failed: %s^7"):format(key, tostring(err)))
    end,
})

function QueueClothingEdit(key, run) queue:Push(key, run) end
function CancelClothingEdits() Runtime.ClothingEditorEpoch = queue:Cancel() end
function Runtime.WaitClothingEditsIdle(timeout) queue:WaitIdle(timeout) end
