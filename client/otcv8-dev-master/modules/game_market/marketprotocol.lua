MarketProtocol = {}

-- private functions

local silent
local protocol
local statistics = runinsandbox('offerstatistic')

-- Jedno miejsce z lista opcode'ow marketu: rejestracja i wyrejestrowanie musza
-- obejmowac dokladnie te same. Liczymy ja dopiero przy uzyciu, bo GameServerOpcodes
-- pochodzi z gamelib i przy wczytywaniu tego pliku moze jeszcze nie istniec.
local function marketOpcodes()
  return {
    GameServerOpcodes.GameServerMarketEnter,
    GameServerOpcodes.GameServerMarketLeave,
    GameServerOpcodes.GameServerMarketDetail,
    GameServerOpcodes.GameServerMarketBrowse,
  }
end

local function send(msg)
  if protocol and not silent then
    protocol:send(msg)
  end
end

local function readMarketOffer(msg, action, var)
  local timestamp = msg:getU32()
  local counter = msg:getU16()

  local itemId = 0
  if var == MarketRequest.MyOffers or var == MarketRequest.MyHistory then
    itemId = msg:getU16()
  else
    itemId = var
  end

  local amount = msg:getU16()
  local price = msg:getU32()
  local playerName
  local state = MarketOfferState.Active
  if var == MarketRequest.MyHistory then
    state = msg:getU8()
  elseif var == MarketRequest.MyOffers then
  else
    playerName = msg:getString()
  end

  return MarketOffer.new({timestamp, counter}, action, Item.create(itemId), amount, price, playerName, state, var)
end

-- parsing protocols
local function parseMarketEnter(protocol, msg)
  local items
  if g_game.getClientVersion() < 944 then
    items = {}
    local itemsCount = msg:getU16()
    for i = 1, itemsCount do
      local itemId = msg:getU16()
      local category = msg:getU8()
      local name = msg:getString()
      table.insert(items, {
        id = itemId,
        category = category,
        name = name
      })
    end    
  end
  
  local balance = 0
  if g_game.getProtocolVersion() <= 1250 or not g_game.getFeature(GameTibia12Protocol) then
    if g_game.getProtocolVersion() >= 981 or g_game.getProtocolVersion() < 944 then
      balance = msg:getU64()
    else
      balance = msg:getU32()
    end
  end
  
  local vocation = -1
  if g_game.getProtocolVersion() >= 944 and g_game.getProtocolVersion() < 950 then
    vocation = msg:getU8() -- get vocation id
  end
  local offers = msg:getU8()

  local depotItems = {}
  local depotCount = msg:getU16()
  for i = 1, depotCount do
    local itemId = msg:getU16() -- item id
    local itemCount = msg:getU16() -- item count

    depotItems[itemId] = itemCount
  end

  signalcall(Market.onMarketEnter, depotItems, offers, balance, vocation, items)
  return true
end

local function parseMarketLeave(protocol, msg)
  Market.onMarketLeave()
  return true
end

local function parseMarketDetail(protocol, msg)
  local itemId = msg:getU16()

  local descriptions = {}
  for i = MarketItemDescription.First, MarketItemDescription.Last do
    if msg:peekU16() ~= 0x00 then
      table.insert(descriptions, {i, msg:getString()}) -- item descriptions
    else
      msg:getU16()
    end
  end

  if g_game.getProtocolVersion() >= 1100 then -- imbuements
    if msg:peekU16() ~= 0x00 then
      table.insert(descriptions, {MarketItemDescription.Last + 1, msg:getString()})
    else
      msg:getU16()
    end  
  end

  local time = (os.time() / 1000) * statistics.SECONDS_PER_DAY;

  local purchaseStats = {}
  local count = msg:getU8()
  for i=1, count do
    local transactions = msg:getU32() -- transaction count
    local totalPrice = msg:getU32() -- total price
    local highestPrice = msg:getU32() -- highest price
    local lowestPrice = msg:getU32() -- lowest price

    local tmp = time - statistics.SECONDS_PER_DAY
    table.insert(purchaseStats, OfferStatistic.new(tmp, MarketAction.Buy, transactions, totalPrice, highestPrice, lowestPrice))
  end

  local saleStats = {}
  count = msg:getU8()
  for i=1, count do
    local transactions = msg:getU32() -- transaction count
    local totalPrice = msg:getU32() -- total price
    local highestPrice = msg:getU32() -- highest price
    local lowestPrice = msg:getU32() -- lowest price

    local tmp = time - statistics.SECONDS_PER_DAY
    table.insert(saleStats, OfferStatistic.new(tmp, MarketAction.Sell, transactions, totalPrice, highestPrice, lowestPrice))
  end

  signalcall(Market.onMarketDetail, itemId, descriptions, purchaseStats, saleStats)
  return true
end

local function parseMarketBrowse(protocol, msg)
  local var = msg:getU16()
  if var == 0xFFFD then
    local requestId, status = msg:getU32(), msg:getU8()
    if status == 0 then Market.onItemPreview(requestId, nil, msg:getString())
    else
      local token, rarity, frame, name, description = msg:getString(), msg:getU8(), msg:getU16(), msg:getString(), msg:getString()
      Market.onItemPreview(requestId, {token=token, rarity=rarity, frame=frame, name=name, description=description})
    end
    return true
  end
  if var == 0 then
    local first, last = msg:getU8() == 1, msg:getU8() == 1
    local offers = {}
    local count = msg:getU16()
    for i = 1, count do
      local timestamp, counter, itemId = msg:getU32(), msg:getU16(), msg:getU16()
      local amount, price, seller = msg:getU16(), msg:getU32(), msg:getString()
      local rarity, frame, name, description = msg:getU8(), msg:getU16(), msg:getString(), msg:getString()
      local item = Item.create(itemId)
      item:setCustomAttribute(1, frame)
      local offer = MarketOffer.new({timestamp, counter}, MarketAction.Sell, item, amount, price, seller, MarketOfferState.Active, 0)
      offer.rarity, offer.name, offer.description = rarity, name, description
      table.insert(offers, offer)
    end
    Market.onListedOffers(offers, first, last)
    return true
  end
  local offers = {}

  local buyOfferCount = msg:getU32()
  for i = 1, buyOfferCount do
    table.insert(offers, readMarketOffer(msg, MarketAction.Buy, var))
  end

  local sellOfferCount = msg:getU32()
  for i = 1, sellOfferCount do
    table.insert(offers, readMarketOffer(msg, MarketAction.Sell, var))
  end

  signalcall(Market.onMarketBrowse, offers, var)
  return true
end

-- public functions
function initProtocol()
  connect(g_game, { onGameStart = MarketProtocol.registerProtocol,
                    onGameEnd = MarketProtocol.unregisterProtocol })

  -- reloading module
  if g_game.isOnline() then
    MarketProtocol.registerProtocol()
  end

  MarketProtocol.silent(false)
end

function terminateProtocol()
  disconnect(g_game, { onGameStart = MarketProtocol.registerProtocol,
                       onGameEnd = MarketProtocol.unregisterProtocol })

  -- reloading module
  MarketProtocol.unregisterProtocol()
  MarketProtocol = nil
end

function MarketProtocol.updateProtocol(_protocol)
  protocol = _protocol
end

function MarketProtocol.registerProtocol()
  if g_game.getFeature(GamePlayerMarket) then
    -- Najpierw sprzatamy po ewentualnej poprzedniej rejestracji (przeladowanie modulu
    -- przy zalogowanym graczu), zeby rejestracja byla powtarzalna zamiast wybuchac.
    for _, opcode in ipairs(marketOpcodes()) do
      ProtocolGame.unregisterOpcode(opcode)
    end
    ProtocolGame.registerOpcode(GameServerOpcodes.GameServerMarketEnter, parseMarketEnter)
    ProtocolGame.registerOpcode(GameServerOpcodes.GameServerMarketLeave, parseMarketLeave)
    ProtocolGame.registerOpcode(GameServerOpcodes.GameServerMarketDetail, parseMarketDetail)
    ProtocolGame.registerOpcode(GameServerOpcodes.GameServerMarketBrowse, parseMarketBrowse)
  end
  MarketProtocol.updateProtocol(g_game.getProtocolGame())
end

-- Wyrejestrowanie idzie **bez** sprawdzania GamePlayerMarket. Flagi funkcji ustawia
-- serwer przy starcie gry i po wylogowaniu potrafia byc juz wyczyszczone - wtedy
-- warunek nie przepuszczal wyrejestrowania, opcode zostawal w tablicy i kolejne
-- logowanie konczylo sie bledem "opcode 246 already registered".
-- Zdjecie niezarejestrowanego opcode jest nieszkodliwe: to zwykle przypisanie nil.
function MarketProtocol.unregisterProtocol()
  for _, opcode in ipairs(marketOpcodes()) do
    ProtocolGame.unregisterOpcode(opcode)
  end
  MarketProtocol.updateProtocol(nil)
end

function MarketProtocol.silent(mode)
  silent = mode
end

-- sending protocols

function MarketProtocol.sendMarketLeave()
  if g_game.getFeature(GamePlayerMarket) then
    local msg = OutputMessage.create()
    msg:addU8(ClientOpcodes.ClientMarketLeave)
    send(msg)
  else
    g_logger.error('MarketProtocol.sendMarketLeave does not support the current protocol.')
  end
end

function MarketProtocol.sendMarketBrowse(browseId)
  if g_game.getFeature(GamePlayerMarket) then
    local msg = OutputMessage.create()
    msg:addU8(ClientOpcodes.ClientMarketBrowse)
    msg:addU16(browseId)
    send(msg)
  else
    g_logger.error('MarketProtocol.sendMarketBrowse does not support the current protocol.')
  end
end

function MarketProtocol.sendMarketBrowseMyOffers()
  MarketProtocol.sendMarketBrowse(MarketRequest.MyOffers)
end

function MarketProtocol.sendMarketBrowseMyHistory()
  MarketProtocol.sendMarketBrowse(MarketRequest.MyHistory)
end

function MarketProtocol.sendMarketCreateOffer(type, spriteId, amount, price, anonymous)
  if g_game.getFeature(GamePlayerMarket) then
    local msg = OutputMessage.create()
    msg:addU8(ClientOpcodes.ClientMarketCreate)
    msg:addU8(type)
    msg:addU16(spriteId)
    msg:addU16(amount)
    msg:addU32(price)
    msg:addU8(anonymous)
    send(msg)
  else
    g_logger.error('MarketProtocol.sendMarketCreateOffer does not support the current protocol.')
  end
end

function MarketProtocol.sendMarketCancelOffer(timestamp, counter)
  if g_game.getFeature(GamePlayerMarket) then
    local msg = OutputMessage.create()
    msg:addU8(ClientOpcodes.ClientMarketCancel)
    msg:addU32(timestamp)
    msg:addU16(counter)
    send(msg)
  else
    g_logger.error('MarketProtocol.sendMarketCancelOffer does not support the current protocol.')
  end
end

function MarketProtocol.sendMarketAcceptOffer(timestamp, counter, amount)
  if g_game.getFeature(GamePlayerMarket) then
    local msg = OutputMessage.create()
    msg:addU8(ClientOpcodes.ClientMarketAccept)
    msg:addU32(timestamp)
    msg:addU16(counter)
    msg:addU16(amount)
    send(msg)
  else
    g_logger.error('MarketProtocol.sendMarketAcceptOffer does not support the current protocol.')
  end
end

-- Type 2 is an exact inventory-item sale. Standard requests remain unchanged for My Offers.
function MarketProtocol.sendMarketCreateItemOffer(item, amount, price, anonymous, requestId, token, preview)
  local pos = item:getPosition()
  local msg = OutputMessage.create()
  msg:addU8(ClientOpcodes.ClientMarketCreate)
  msg:addU8(preview and 3 or 2)
  msg:addU16(item:getId())
  msg:addU16(amount)
  msg:addU32(price)
  msg:addU8(anonymous)
  msg:addU16(pos.x)
  msg:addU16(pos.y)
  msg:addU8(pos.z)
  msg:addU8(item:getStackPos())
  msg:addU16(item:getCustomAttribute(1) or 0)
  msg:addU32(requestId)
  msg:addString(token or '')
  send(msg)
end
