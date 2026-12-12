-- Loads the single Arabic catalog. This file contains no translation values.
-- Run as a shared script before implementation files using JRS_AR.
local raw = LoadResourceFile('jrs_core', 'translations/ar.js')
if type(raw) ~= 'string' then
    error('jrs_core: missing translations/ar.js; start jrs_core before its consumers')
end
local firstMarker = '/* JRS_AR_JSON_BEGIN */'
local lastMarker = '/* JRS_AR_JSON_END */'
local first = raw:find(firstMarker, 1, true)
local last = raw:find(lastMarker, 1, true)
if not first or not last or last <= first then
    error('jrs_core: Arabic catalog JSON markers are missing or invalid')
end
local ok, values = pcall(json.decode, raw:sub(first + #firstMarker, last - 1))
if not ok or type(values) ~= 'table' then
    error('jrs_core: translations/ar.js must contain a valid JSON object between its markers')
end
JRS_AR = values
