-- Copyright (c) JRS. Initialize only the resource-owned horse table.
JRSStablesReady=false
MySQL.ready(function()
    local ok,err=pcall(function() MySQL.query.await(LoadResourceFile(GetCurrentResourceName(),'sql/horses.sql')) end)
    JRSStablesReady=ok
    if not ok then print('[jrs_stables] Horse schema unavailable: '..tostring(err)) end
end)
