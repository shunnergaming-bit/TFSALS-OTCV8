-- Wspolna warstwa HTTP dla okien "Create Account" i "Create Character".
--
-- TFS nie ma w protokole ani zakladania konta, ani tworzenia postaci, wiec oba
-- okna gadaja z koncowka na stronie (myaac/api/client.php; do 27.10.2026 znotex). Adres siedzi w
-- Services.account w init.lua.

AccountService = {}

function AccountService.getUrl()
  if type(Services) == "table" and type(Services.account) == "string" then
    return Services.account
  end
  return ""
end

function AccountService.isAvailable()
  return AccountService.getUrl():len() > 0 and g_http ~= nil and g_http.post ~= nil
end

-- callback(result, error): result to tabela z odpowiedzi, error to gotowy tekst dla gracza.
function AccountService.request(action, data, callback)
  if not AccountService.isAvailable() then
    return callback(nil, tr('This client has no account service configured.'))
  end

  local payload = {action = action}
  for key, value in pairs(data or {}) do
    payload[key] = value
  end

  HTTP.postJSON(AccountService.getUrl(), payload, function(response, err)
    if err then
      return callback(nil, tr('Connection failed: %s', err))
    end
    if type(response) ~= "table" then
      return callback(nil, tr('The server sent an invalid response.'))
    end
    if not response.ok then
      local message = response.error
      if type(message) ~= "string" or message:len() == 0 then
        message = tr('Request failed.')
      end
      return callback(nil, message)
    end
    return callback(response, nil)
  end)
end
