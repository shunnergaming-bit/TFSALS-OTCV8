-- Okno zakladania konta, otwierane przyciskiem w oknie logowania.

CreateAccount = {}

local window
local accountEdit
local passwordEdit
local passwordRepeatEdit
local emailEdit
local infoLabel
local createButton
local busy = false

local DEFAULT_INFO = tr('Your account name and password are what you log in with.')

local function setInfo(text, color)
  infoLabel:setText(text)
  infoLabel:setColor(color or '#e7c766')
end

local function setBusy(value)
  busy = value
  createButton:setEnabled(not value)
end

local function onCreateResult(result, err)
  setBusy(false)

  if err then
    return setInfo(err, '#e05a4f')
  end

  local account = accountEdit:getText()
  local password = passwordEdit:getText()

  CreateAccount.hide()

  -- Konto jest gotowe od razu (strona nie wysyla maili aktywacyjnych), wiec
  -- wpisujemy je do okna logowania - gracz ma tylko kliknac Login.
  EnterGame.setAccount(account, password)

  local infoBox = displayInfoBox(tr('Create Account'),
    tr('Account %s has been created.\nLog in and create your first character.', account))
  infoBox.onOk = function() EnterGame.show() end
end

function CreateAccount.init()
  if USE_NEW_ENERGAME then return end

  window = g_ui.displayUI('createaccount')
  window:hide()

  accountEdit = window:getChildById('accountName')
  passwordEdit = window:getChildById('password')
  passwordRepeatEdit = window:getChildById('passwordRepeat')
  emailEdit = window:getChildById('email')
  infoLabel = window:getChildById('infoLabel')
  createButton = window:getChildById('createButton')
end

function CreateAccount.terminate()
  if window then
    window:destroy()
    window = nil
  end
  CreateAccount = nil
end

function CreateAccount.show()
  if not window then return end
  if not AccountService.isAvailable() then
    return displayErrorBox(tr('Create Account'), tr('This client has no account service configured.'))
  end

  accountEdit:clearText()
  passwordEdit:clearText()
  passwordRepeatEdit:clearText()
  emailEdit:clearText()
  setInfo(DEFAULT_INFO)
  setBusy(false)

  if EnterGame then
    EnterGame.hide()
  end

  window:show()
  window:raise()
  window:focus()
  accountEdit:focus()
end

function CreateAccount.hide()
  if not window then return end
  window:hide()
  if EnterGame and not g_game.isOnline() then
    EnterGame.show()
  end
end

function CreateAccount.submit()
  if not window or busy then return end

  local account = accountEdit:getText():trim()
  local password = passwordEdit:getText()
  local passwordRepeat = passwordRepeatEdit:getText()
  local email = emailEdit:getText():trim()

  if account:len() == 0 or password:len() == 0 or email:len() == 0 then
    return setInfo(tr('You need to fill in all fields.'), '#e05a4f')
  end
  if account:len() < 3 then
    return setInfo(tr('Your account name must be at least 3 characters.'), '#e05a4f')
  end
  if not account:match("^[%a%d]+$") then
    return setInfo(tr('Your account name can only contain letters and digits.'), '#e05a4f')
  end
  if password:len() < 6 then
    return setInfo(tr('Your password must be at least 6 characters.'), '#e05a4f')
  end
  if password ~= passwordRepeat then
    return setInfo(tr('Your passwords do not match.'), '#e05a4f')
  end
  if not email:match("^[^@%s]+@[^@%s]+%.[^@%s]+$") then
    return setInfo(tr('A valid email address is required.'), '#e05a4f')
  end

  setBusy(true)
  setInfo(tr('Creating account...'))

  AccountService.request('create_account', {
    account = account,
    password = password,
    email = email
  }, onCreateResult)
end
