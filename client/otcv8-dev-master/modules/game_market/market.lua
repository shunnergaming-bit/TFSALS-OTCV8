--[[
    Finalizing Market:
      Note: Feel free to work on any area and submit
            it as a pull request from your git fork.

      BeniS's Skype: benjiz69

      List:
      * Add offer management:
        - Current Offers
        - Offer History

      * Clean up the interface building
        - Add a new market interface file to handle building?

      * Extend information features
        - Hover over offers for purchase information (balance after transaction, etc)
  ]]

Market = {}

local protocol = runinsandbox('marketprotocol')

marketWindow = nil
mainTabBar = nil
offersTabBar = nil

marketOffersPanel = nil
browsePanel = nil
itemOffersPanel = nil
myOffersPanel = nil
currentOffersPanel = nil
myCurrentOffersTab = nil
myOfferHistoryTab = nil
offerHistoryPanel = nil
itemsPanel = nil
selectedOffer = {}
selectedMyOffer = {}

nameLabel = nil
feeLabel = nil
priceEdit = nil
listingHintLabel = nil
dropArea = nil
offersCountLabel = nil
emptyOffersLabel = nil
balanceLabel = nil
searchEdit = nil
radioItemSet = nil
selectedItem = nil
categoryList = nil
subCategoryList = nil
slotFilterList = nil
createOfferButton = nil
buyButton = nil
sellButton = nil
anonymous = nil
filterButtons = {}

buyOfferTable = nil
sellOfferTable = nil

buyCancelButton = nil
sellCancelButton = nil
buyMyOfferTable = nil
sellMyOfferTable = nil
myOfferHistoryTabel = nil

offerExhaust = {}
marketOffers = {}
marketItems = {}
marketItemNames = {}
information = {}
currentItems = {}
lastCreatedOffer = 0
fee = 0
averagePrice = 0
tibiaCoins = 0

loaded = false
listedOffers = {}
droppedItem = nil
local dropRequestId = 0
local dropToken
local droppedAmount = 1
local droppedRarity = 0
local listingPending = false
local rarityNames = {[0]='Common', 'Magic', 'Rare', 'Legendary', 'Unique', 'Mythic Unique'}
local rarityColors = {[0]='#c8c8c8', '#6a9bff', '#b45ef7', '#ffd24a', '#d08a3c', '#3fdc84'}

local function isItemValid(item, category, searchFilter)
  if not item or not item.marketData then
    return false
  end

  if not category then
    category = MarketCategory.All
  end
  if item.marketData.category ~= category and category ~= MarketCategory.All then
    return false
  end

  -- filter item
  local slotFilter = false
  if slotFilterList:isEnabled() then
    slotFilter = getMarketSlotFilterId(slotFilterList:getCurrentOption().text)
  end
  local marketData = item.marketData

  local filterVocation = filterButtons[MarketFilters.Vocation]:isChecked()
  local filterLevel = filterButtons[MarketFilters.Level]:isChecked()

  if slotFilter then
    if slotFilter ~= 255 and item.thingType:getClothSlot() ~= slotFilter then
      return false
    end
  end
  local player = g_game.getLocalPlayer()
  if filterLevel and marketData.requiredLevel and player:getLevel() < marketData.requiredLevel then
    return false
  end
  if filterVocation and marketData.restrictVocation and marketData.restrictVocation > 0 then
    local voc = Bit.bit(information.vocation)
    if not Bit.hasBit(marketData.restrictVocation, voc) then
      return false
    end
  end
  if searchFilter then
    return (item.offer and item.offer.name or marketData.name):lower():find(searchFilter:lower(), 1, true)
  end
  return true
end

local function clearItems()
  currentItems = {}
  Market.refreshItemsWidget()
end

local function clearOffers()
  marketOffers[MarketAction.Buy] = {}
  marketOffers[MarketAction.Sell] = {}
  buyOfferTable:clearData()
  sellOfferTable:clearData()
end

local function clearMyOffers()
  selectedMyOffer = {}
  if buyCancelButton then buyCancelButton:setEnabled(false) end
  if sellCancelButton then sellCancelButton:setEnabled(false) end
  marketOffers[MarketAction.Buy] = {}
  marketOffers[MarketAction.Sell] = {}
  buyMyOfferTable:clearData()
  sellMyOfferTable:clearData()
  myOfferHistoryTabel:clearData()
end

local function clearFilters()
  for _, filter in pairs(filterButtons) do
    if filter and filter:isChecked() ~= filter.default then
      filter:setChecked(filter.default)
    end
  end
end

local function clearFee()
  feeLabel:setText('Listing fee: --')
  fee = 20
end

local snapshotSerial, snapshotKey, snapshotKind = 0, nil, nil
local snapshotOffers = {}
local catalogueSerial = 0

local function bindOfferTooltip(widget, offer)
  if modules.game_itemtooltip then modules.game_itemtooltip.bindMarket(widget, offer) end
end

local function decorateOfferRow(row, offer, column)
  row:setHeight(30)
  local cell = row:getChildByIndex(column)
  cell:setTextOffset({x=29, y=0})
  cell:setTextWrap(false)
  local icon = g_ui.createWidget('Item', cell)
  icon:setSize({width=26, height=26})
  icon:addAnchor(AnchorLeft, 'parent', AnchorLeft)
  icon:addAnchor(AnchorVerticalCenter, 'parent', AnchorVerticalCenter)
  icon:setVirtual(true)
  icon:setPhantom(true)
  icon:setItem(offer:getItem())
  if refreshItemFrame then refreshItemFrame(icon) end
  bindOfferTooltip(row, offer)
  if offer.tooltipInfo then
    cell:setText(offer.tooltipInfo.name)
    cell.sortvalue = offer.tooltipInfo.name
    cell:setColor(offer.tooltipInfo.rarityColor or '#cccccc')
  end
end

local function addOffer(offer, offerType)
  if not offer then
    return false
  end
  local id = offer:getId()
  local player = offer:getPlayer()
  local amount = offer:getAmount()
  local price = offer:getPrice()
  local timestamp = offer:getTimeStamp()
  local itemName = marketItemNames[offer:getItem():getId()]
  if not itemName then
    itemName = offer:getItem():getMarketData().name
  end

  buyOfferTable:toggleSorting(false)
  sellOfferTable:toggleSorting(false)

  buyMyOfferTable:toggleSorting(false)
  sellMyOfferTable:toggleSorting(false)
  
  if amount < 1 then return false end
  if offerType == MarketAction.Buy then
    if offer.warn then
      buyOfferTable:setColumnStyle('OfferTableWarningColumn', true)
    end

    local row = nil
    if offer.var == MarketRequest.MyOffers then
      row = buyMyOfferTable:addRow({
        {text = itemName},
        {text = comma_value(price*amount), sortvalue = price*amount},
        {text = comma_value(price), sortvalue = price},
        {text = amount},
        {text = string.gsub(os.date('%H:%M %d/%m/%y', timestamp), " ", "  "), sortvalue = timestamp}
      })
    else
      row = buyOfferTable:addRow({
        {text = player},
        {text = amount},
        {text = comma_value(price*amount), sortvalue = price*amount},
        {text = comma_value(price), sortvalue = price},
        {text = string.gsub(os.date('%H:%M %d/%m/%y', timestamp), " ", "  ")}
      })
    end
    row.ref = id
    if offer.var == MarketRequest.MyOffers then decorateOfferRow(row, offer, 1) end

    if offer.warn and offer.var ~= MarketRequest.MyOffers then
      row:setTooltip(tr('This offer is 25%% below the average market price'))
      buyOfferTable:setColumnStyle('OfferTableColumn', true)
    end
  else
    if offer.warn then
      sellOfferTable:setColumnStyle('OfferTableWarningColumn', true)
    end

    local row = nil
    if offer.var == MarketRequest.MyOffers then
      row = sellMyOfferTable:addRow({
        {text = itemName},
        {text = comma_value(price*amount), sortvalue = price*amount},
        {text = comma_value(price), sortvalue = price},
        {text = amount},
        {text = string.gsub(os.date('%H:%M %d/%m/%y', timestamp), " ", "  "), sortvalue = timestamp}
      })
    else
      row = sellOfferTable:addRow({
        {text = player},
        {text = amount},
        {text = comma_value(price*amount), sortvalue = price*amount},
        {text = comma_value(price), sortvalue = price},
        {text = string.gsub(os.date('%H:%M %d/%m/%y', timestamp), " ", "  "), sortvalue = timestamp}
      })
    end
    row.ref = id
    if offer.var == MarketRequest.MyOffers then decorateOfferRow(row, offer, 1) end

    if offer.warn and offer.var ~= MarketRequest.MyOffers then
      row:setTooltip(tr('This offer is 25%% above the average market price'))
      sellOfferTable:setColumnStyle('OfferTableColumn', true)
    end
  end

  buyOfferTable:toggleSorting(false)
  sellOfferTable:toggleSorting(false)
  buyOfferTable:sort()
  sellOfferTable:sort()

  buyMyOfferTable:toggleSorting(false)
  sellMyOfferTable:toggleSorting(false)
  buyMyOfferTable:sort()
  sellMyOfferTable:sort()

  return true
end

local function mergeOffer(offer)
  if not offer then
    return false
  end

  local id = offer:getId()
  local offerType = offer:getType()
  local amount = offer:getAmount()
  local replaced = false

  if offerType == MarketAction.Buy then
    if averagePrice > 0 then
      offer.warn = offer:getPrice() <= averagePrice - math.floor(averagePrice / 4)
    end

    for i = 1, #marketOffers[MarketAction.Buy] do
      local o = marketOffers[MarketAction.Buy][i]
      -- replace existing offer
      if o:isEqual(id) then
        marketOffers[MarketAction.Buy][i] = offer
        replaced = true
      end
    end
    if not replaced then
      table.insert(marketOffers[MarketAction.Buy], offer)
    end
  else
    if averagePrice > 0 then
      offer.warn = offer:getPrice() >= averagePrice + math.floor(averagePrice / 4)
    end

    for i = 1, #marketOffers[MarketAction.Sell] do
      local o = marketOffers[MarketAction.Sell][i]
      -- replace existing offer
      if o:isEqual(id) then
        marketOffers[MarketAction.Sell][i] = offer
        replaced = true
      end
    end
    if not replaced then
      table.insert(marketOffers[MarketAction.Sell], offer)
    end
  end
  return true
end

local function updateOffers(offers)
  if not buyMyOfferTable or not sellMyOfferTable then return end
  -- Personal responses must not erase the public catalogue or its selection.
  clearMyOffers()

  for _, offer in pairs(offers) do
    mergeOffer(offer)
  end
  for type, offers in pairs(marketOffers) do
    for i = 1, #offers do
      addOffer(offers[i], type)
    end
  end
end

local function updateHistoryOffers(offers)
  myOfferHistoryTabel:toggleSorting(false)
  for _, offer in ipairs(offers) do
    local offerType = offer:getType()
    local id = offer:getId()
    local player = offer:getPlayer()
    local amount = offer:getAmount()
    local price = offer:getPrice()
    local timestamp = offer:getTimeStamp()
    local itemName = marketItemNames[offer:getItem():getId()]
    if not itemName then
      itemName = offer:getItem():getMarketData().name
    end
        
    local offerTypeName = "?"
    if offerType == MarketAction.Buy then
      offerTypeName = "Buy"
    elseif offerType == MarketAction.Sell then
      offerTypeName = "Sell"
    end
    
    local row = myOfferHistoryTabel:addRow({
      {text = offerTypeName},
      {text = itemName},
      {text = comma_value(price*amount), sortvalue = price*amount},
      {text = comma_value(price), sortvalue = price},
      {text = amount},
      {text = string.gsub(os.date('%H:%M %d/%m/%y', timestamp), " ", "  "), sortvalue = timestamp}
    })
    decorateOfferRow(row, offer, 2)
  end
  myOfferHistoryTabel:toggleSorting(false)
  myOfferHistoryTabel:sort()
end

local function updateSelectedItem(widget)
  local offer = widget.item.offer
  if not offer then return end
  selectedOffer[MarketAction.Buy] = offer
  buyButton:setEnabled(information.balance >= offer:getPrice())
end

local function updateBalance(balance)
  local balance = tonumber(balance)
  if not balance then
    return
  end

  if balance < 0 then balance = 0 end
  information.balance = balance

  balanceLabel:setText('Balance: '.. comma_value(balance) ..' gold')
  balanceLabel:resizeToText()
end

local function updateFee(price, amount)
  fee = math.floor((price * amount + 99) / 100)
  if fee < 20 then
    fee = 20
  elseif fee > 1000 then
    fee = 1000
  end
  feeLabel:setText('Listing fee: '.. comma_value(fee) .. ' gold')
  feeLabel:resizeToText()
end

local function destroyAmountWindow()
  if amountWindow then
    amountWindow:destroy()
    amountWindow = nil
  end
end

local function cancelMyOffer(actionType)
  local offer = selectedMyOffer[actionType]
  if not offer then return end
  MarketProtocol.sendMarketCancelOffer(offer:getTimeStamp(), offer:getCounter())
  Market.refreshMyOffers()
end

local function openAmountWindow(callback, actionType, actionText)
  if not Market.isOfferSelected(actionType) then
    return
  end

  amountWindow = g_ui.createWidget('AmountWindow', rootWidget)
  amountWindow:lock()

  local offer = selectedOffer[actionType]
  local item = offer:getItem()

  local maximum = offer:getAmount()
  if actionType == MarketAction.Sell then
    local depot = Market.getDepotCount(item:getId())
    if maximum > depot then
      maximum = depot
    end
  else
    maximum = math.min(maximum, math.floor(information.balance / offer:getPrice()))
  end

  if item:isStackable() then
    maximum = math.min(maximum, MarketMaxAmountStackable)
  else
    maximum = math.min(maximum, MarketMaxAmount)
  end

  local itembox = amountWindow:getChildById('item')
  itembox:setItem(item)
  if refreshItemFrame then refreshItemFrame(itembox) end

  local scrollbar = amountWindow:getChildById('amountScrollBar')
  scrollbar:setText(comma_value(offer:getPrice()) ..'gp')

  scrollbar.onValueChange = function(widget, value)
    widget:setText(comma_value(value*offer:getPrice())..'gp')
    itembox:setText(comma_value(value))
  end
  scrollbar:setRange(1, maximum)
  scrollbar:setValue(1)

  local okButton = amountWindow:getChildById('buttonOk')
  if actionText then
    okButton:setText(actionText)
  end

  local okFunc = function()
    local counter = offer:getCounter()
    local timestamp = offer:getTimeStamp()
    callback(scrollbar:getValue(), timestamp, counter)
    destroyAmountWindow()
  end

  local cancelButton = amountWindow:getChildById('buttonCancel')
  local cancelFunc = function()
    destroyAmountWindow()
  end

  amountWindow.onEnter = okFunc
  amountWindow.onEscape = cancelFunc

  okButton.onClick = okFunc
  cancelButton.onClick = cancelFunc
end

local function onSelectSellOffer(table, selectedRow, previousSelectedRow)
  updateBalance()
  for _, offer in pairs(listedOffers) do
    if offer:isEqual(selectedRow.ref) then
      selectedOffer[MarketAction.Buy] = offer
    end
  end

  local offer = selectedOffer[MarketAction.Buy]
  if offer then
      local price = offer:getPrice()
    if price > information.balance then
      balanceLabel:setColor('#b22222') -- red
      buyButton:setEnabled(false)
    else
      local slice = (information.balance / 2)
      if (price/slice) * 100 <= 40 then
        color = '#008b00' -- green
      elseif (price/slice) * 100 <= 70 then
        color = '#eec900' -- yellow
      else
        color = '#ee9a00' -- orange
      end
      balanceLabel:setColor(color)
      buyButton:setEnabled(true)
    end
  end
end

local function onSelectBuyOffer(table, selectedRow, previousSelectedRow)
  updateBalance()
  for _, offer in pairs(marketOffers[MarketAction.Buy]) do
    if offer:isEqual(selectedRow.ref) then
      selectedOffer[MarketAction.Sell] = offer
      if Market.getDepotCount(offer:getItem():getId()) > 0 then
        sellButton:setEnabled(true)
      else
        sellButton:setEnabled(false)
      end
    end
  end
end

local function onSelectMyBuyOffer(table, selectedRow, previousSelectedRow)
  for _, offer in pairs(marketOffers[MarketAction.Buy]) do
    if offer:isEqual(selectedRow.ref) then
      selectedMyOffer[MarketAction.Buy] = offer
      buyCancelButton:setEnabled(true)
    end
  end
end

local function onSelectMySellOffer(table, selectedRow, previousSelectedRow)
  for _, offer in pairs(marketOffers[MarketAction.Sell]) do
    if offer:isEqual(selectedRow.ref) then
      selectedMyOffer[MarketAction.Sell] = offer
      sellCancelButton:setEnabled(true)
    end
  end
end

local function onChangeCategory(combobox, option)
  local id = getMarketCategoryId(option)
  if id == MarketCategory.MetaWeapons then
    -- enable and load weapons filter/items
    subCategoryList:setEnabled(true)
    slotFilterList:setEnabled(true)
    local subId = getMarketCategoryId(subCategoryList:getCurrentOption().text)
    Market.loadMarketItems(subId)
  else
    subCategoryList:setEnabled(false)
    slotFilterList:setEnabled(false)
    Market.loadMarketItems(id) -- load standard filter
  end
end

local function onChangeSubCategory(combobox, option)
  Market.loadMarketItems(getMarketCategoryId(option))
  slotFilterList:clearOptions()

  local subId = getMarketCategoryId(subCategoryList:getCurrentOption().text)
  local slots = MarketCategoryWeapons[subId].slots
  for _, slot in pairs(slots) do
    if table.haskey(MarketSlotFilters, slot) then
      slotFilterList:addOption(MarketSlotFilters[slot])
    end
  end
  slotFilterList:setEnabled(true)
end

local function onChangeSlotFilter(combobox, option)
  Market.updateCurrentItems()
end

function Market.updateListingPrice()
  if not droppedItem then clearFee(); return end
  local price = priceEdit:getValue()
  updateFee(price, droppedAmount)
  if droppedAmount > 1 then
    listingHintLabel:setText(droppedAmount .. ' items | ' .. comma_value(price) .. ' gold each | ' .. comma_value(price * droppedAmount) .. ' gold total')
  elseif dropToken then
    listingHintLabel:setText((rarityNames[droppedRarity] or 'Common') .. ' | Hover to inspect the item')
  end
end

local function onMarketMessage(messageMode, message)
  Market.displayMessage(message)
end

local function initMarketItems(items)
  for c = MarketCategory.First, MarketCategory.Last do
    marketItems[c] = {}
  end
  marketItemNames = {}
  
  -- save a list of items which are already added
  local itemSet = {}
  
  -- parse items send by server
  if items then
    for _, entry in ipairs(items) do
      local item = Item.create(entry.id)
      local thingType = g_things.getThingType(entry.id, ThingCategoryItem)
      if item and thingType and not marketItemNames[entry.id] then
        -- create new marketItem block
        local marketItem = {
          displayItem = item,
          thingType = thingType,
          marketData = {
            name = entry.name,
            category = entry.category,
            requiredLevel = 0,
            restrictVocation = 0,
            showAs = entry.id,
            tradeAs = entry.id
          }
        }
     
        -- add new market item
        if marketItems[entry.category] ~= nil then
          table.insert(marketItems[entry.category], marketItem)
          marketItemNames[entry.id] = entry.name
        end
      end
    end
    Market.updateCategories()
    return
  end

  -- populate all market items
  local types = g_things.findThingTypeByAttr(ThingAttrMarket, 0)
  for i = 1, #types do
    local itemType = types[i]

    local item = Item.create(itemType:getId())
    if item then
      local marketData = itemType:getMarketData()
      if not table.empty(marketData) and not itemSet[marketData.tradeAs] then
          -- Some items use a different sprite in Market
          item:setId(marketData.showAs)

          -- create new marketItem block
          local marketItem = {
            displayItem = item,
            thingType = itemType,
            marketData = marketData
          }

          -- add new market item
          if marketItems[marketData.category] ~= nil then
            table.insert(marketItems[marketData.category], marketItem)
            itemSet[marketData.tradeAs] = true
          end
      end
    end
  end
end

local function initInterface()
  -- TODO: clean this up
  -- setup main tabs
  mainTabBar = marketWindow:getChildById('mainTabBar')
  mainTabBar:setContentWidget(marketWindow:getChildById('mainTabContent'))

  -- setup 'Market Offer' section tabs
  marketOffersPanel = g_ui.loadUI('ui/marketoffers')
  mainTabBar:addTab(tr('Market Offers'), marketOffersPanel)
  
  -- These are single views, so attach them directly without redundant tabs.
  browsePanel = g_ui.loadUI('ui/marketoffers/browse', marketOffersPanel:getChildById('leftTabContent'))
  browsePanel:fill('parent')
  itemOffersPanel = g_ui.loadUI('ui/marketoffers/itemoffers', marketOffersPanel:getChildById('rightTabContent'))
  itemOffersPanel:fill('parent')

  -- setup 'My Offer' section tabs
  myOffersPanel = g_ui.loadUI('ui/myoffers')
  local myOffersTab = mainTabBar:addTab(tr('My Offers'), myOffersPanel)

  offersTabBar = myOffersPanel:getChildById('offersTabBar')
  offersTabBar:setContentWidget(myOffersPanel:getChildById('offersTabContent'))

  currentOffersPanel = g_ui.loadUI('ui/myoffers/currentoffers')
  myCurrentOffersTab = offersTabBar:addTab(tr('Current Offers'), currentOffersPanel)

  offerHistoryPanel = g_ui.loadUI('ui/myoffers/offerhistory')
  myOfferHistoryTab = offersTabBar:addTab(tr('Offer History'), offerHistoryPanel)

  balanceLabel = marketWindow:getChildById('balanceLabel')

  mainTabBar.onTabChange = function(widget, tab)
    if tab == myOffersTab then
      local ctab = offersTabBar:getCurrentTab()
      if ctab == myCurrentOffersTab then
        Market.refreshMyOffers()    
      elseif ctab == myOfferHistoryTab then
        Market.refreshMyOffersHistory()
      end      
    else
      -- TabBar emits this before assigning its current tab. Use the destination
      -- directly, and ignore personal snapshots which are still in flight.
      snapshotKey = nil
      Market.updateCurrentItems()
      MarketProtocol.sendMarketBrowse(0)
    end
  end
  
  offersTabBar.onTabChange = function(widget, tab)
    if tab == myCurrentOffersTab then
      Market.refreshMyOffers()    
    elseif tab == myOfferHistoryTab then
      Market.refreshMyOffersHistory()
    end
  end

  -- setup offers
  buyButton = itemOffersPanel:getChildById('buyButton')
  buyButton.onClick = function() openAmountWindow(Market.acceptMarketOffer, MarketAction.Buy, 'Buy') end

  sellButton = itemOffersPanel:getChildById('sellButton')
  sellButton.onClick = function() openAmountWindow(Market.acceptMarketOffer, MarketAction.Sell, 'Sell') end

  -- Listing is always a sale of the exact item or entire stack that was dropped.
  local listingPanel = marketOffersPanel:getChildById('listingPanel')
  dropArea = listingPanel:getChildById('dropArea')
  nameLabel = dropArea:getChildById('nameLabel')
  listingHintLabel = dropArea:getChildById('listingHintLabel')
  selectedItem = dropArea:getChildById('selectedItem')
  dropArea.onDrop = Market.dropItem
  marketOffersPanel.onDrop = Market.dropItem
  itemOffersPanel.onDrop = Market.dropItem
  browsePanel.onDrop = Market.dropItem

  priceEdit = listingPanel:getChildById('priceEdit')
  priceEdit.onValueChange = Market.updateListingPrice
  feeLabel = listingPanel:getChildById('feeLabel')
  anonymous = listingPanel:getChildById('anonymousCheckBox')
  createOfferButton = listingPanel:getChildById('createOfferButton')
  createOfferButton.onClick = Market.createNewOffer
  offersCountLabel = itemOffersPanel:getChildById('offersCountLabel')
  emptyOffersLabel = itemOffersPanel:getChildById('emptyOffersLabel')
  Market.clearSelectedItem()

  -- setup filters
  filterButtons[MarketFilters.Vocation] = browsePanel:getChildById('filterVocation')
  filterButtons[MarketFilters.Level] = browsePanel:getChildById('filterLevel')
  filterButtons[MarketFilters.SearchAll] = browsePanel:getChildById('filterSearchAll')

  -- set filter default values
  clearFilters()

  -- hook filters
  for _, filter in pairs(filterButtons) do
    filter.onCheckChange = Market.updateCurrentItems
  end

  searchEdit = browsePanel:getChildById('searchEdit')
  categoryList = browsePanel:getChildById('categoryComboBox')
  subCategoryList = browsePanel:getChildById('subCategoryComboBox')
  slotFilterList = browsePanel:getChildById('slotComboBox')

  slotFilterList:addOption(MarketSlotFilters[255])
  slotFilterList:setEnabled(false)
  
  Market.updateCategories()
  
  -- hook item filters
  categoryList.onOptionChange = onChangeCategory
  subCategoryList.onOptionChange = onChangeSubCategory
  slotFilterList.onOptionChange = onChangeSlotFilter

  -- setup tables
  buyOfferTable = itemOffersPanel:recursiveGetChildById('buyingTable')
  sellOfferTable = itemOffersPanel:recursiveGetChildById('sellingTable')
  buyOfferTable.onSelectionChange = onSelectBuyOffer
  sellOfferTable.onSelectionChange = onSelectSellOffer

  -- setup my offers
  buyMyOfferTable = currentOffersPanel:recursiveGetChildById('myBuyingTable')
  sellMyOfferTable = currentOffersPanel:recursiveGetChildById('mySellingTable')
  myOfferHistoryTabel = offerHistoryPanel:recursiveGetChildById('myHistoryTable')
  
  buyMyOfferTable.onSelectionChange = onSelectMyBuyOffer
  sellMyOfferTable.onSelectionChange = onSelectMySellOffer

  buyCancelButton = currentOffersPanel:getChildById('buyCancelButton')
  buyCancelButton.onClick = function() cancelMyOffer(MarketAction.Buy) end

  sellCancelButton = currentOffersPanel:getChildById('sellCancelButton')
  sellCancelButton.onClick = function() cancelMyOffer(MarketAction.Sell) end



  buyOfferTable:setSorting(4, TABLE_SORTING_DESC)
  sellOfferTable:setSorting(4, TABLE_SORTING_ASC)

  buyMyOfferTable:setSorting(3, TABLE_SORTING_DESC)
  sellMyOfferTable:setSorting(3, TABLE_SORTING_DESC)
  myOfferHistoryTabel:setSorting(6, TABLE_SORTING_DESC)
end

function init()
  g_ui.importStyle('market')
  g_ui.importStyle('ui/general/markettabs')
  g_ui.importStyle('ui/general/marketbuttons')
  g_ui.importStyle('ui/general/marketcombobox')
  g_ui.importStyle('ui/general/amountwindow')

  offerExhaust[MarketAction.Sell] = 10
  offerExhaust[MarketAction.Buy] = 20

  registerMessageMode(MessageModes.Market, onMarketMessage)

  protocol.initProtocol()
  connect(g_game, { onGameEnd = Market.reset })
  connect(g_game, { onGameEnd = Market.close })
  connect(g_game, { onGameStart = Market.updateCategories })
  connect(g_game, { onCoinBalance = Market.onCoinBalance })
  
  marketWindow = g_ui.createWidget('MarketWindow', rootWidget)
  marketWindow:hide()

  initInterface() -- build interface
end

function terminate()
  Market.close()

  unregisterMessageMode(MessageModes.Market, onMarketMessage)

  protocol.terminateProtocol()
  disconnect(g_game, { onGameEnd = Market.reset })
  disconnect(g_game, { onGameEnd = Market.close })
  disconnect(g_game, { onGameStart = Market.updateCategories })
  disconnect(g_game, { onCoinBalance = Market.onCoinBalance })

  destroyAmountWindow()
  marketWindow:destroy()

  Market = nil
end

function Market.reset()
  balanceLabel:setColor('#bbbbbb')
  Market.clearSelectedItem()
  categoryList:setCurrentOption(getMarketCategoryName(MarketCategory.All))
  searchEdit:setText('')
  clearFilters()
  if not table.empty(information) then
    Market.updateCurrentItems()
  end
end

function Market.updateCategories()
  categoryList:clearOptions()
  subCategoryList:clearOptions()
  
  local categories = {}
  local addedCategories = {}
  for _, c in ipairs(g_things.getMarketCategories()) do
    table.insert(categories, getMarketCategoryName(c) or "Unknown")
    addedCategories[c] = true
  end
  for c, items in ipairs(marketItems) do
    if #items > 0 and not addedCategories[c] then
      table.insert(categories, getMarketCategoryName(c) or "Unknown")      
      addedCategories[c] = true
    end
  end
  
  table.sort(categories)
  categoryList:addOption(getMarketCategoryName(MarketCategory.All))
  for _, c in ipairs(categories) do
      categoryList:addOption(c)
  end
  
  for i = MarketCategory.Ammunition, MarketCategory.WandsRods do
    subCategoryList:addOption(getMarketCategoryName(i))
  end
  
  categoryList:addOption(getMarketCategoryName(255)) -- meta weapons
  categoryList:setCurrentOption(getMarketCategoryName(MarketCategory.All))
  subCategoryList:setEnabled(false)
end

function Market.displayMessage(message)
  if marketWindow:isHidden() then return end

  local infoBox = displayInfoBox(tr('Market Error'), message)
  infoBox:lock()
end

function Market.clearSelectedItem()
  dropRequestId = dropRequestId + 1
  dropToken, droppedItem = nil, nil
  droppedAmount, droppedRarity, listingPending = 1, 0, false
  selectedItem.item = nil
  selectedItem:setItem(nil)
  selectedItem:setText('')
  selectedItem:removeTooltip()
  nameLabel:setText('Drag an item here')
  nameLabel:setColor('#cdd7e1')
  nameLabel:removeTooltip()
  listingHintLabel:setText('From your inventory, backpack or depot')
  if modules.game_itemtooltip then modules.game_itemtooltip.setItemPreview(dropArea, nil) end
  anonymous:setChecked(false)
  Market.resetCreateOffer(true)
  Market.enableCreateOffer(false)
end

function Market.isItemSelected()
  return selectedItem and selectedItem.item
end

function Market.isOfferSelected(type)
  return selectedOffer[type] and not selectedOffer[type]:isNull()
end

function Market.getDepotCount(itemId)
  if not information.depotItems then
    return 0
  end
  return information.depotItems[itemId] or 0
end

function Market.enableCreateOffer(enable)
  priceEdit:setEnabled(enable)
  anonymous:setEnabled(enable)
  createOfferButton:setEnabled(enable)
  createOfferButton:setText(listingPending and 'Listing...' or 'List Item')
end

function Market.close(notify)
  snapshotKey = nil
  if modules.game_itemtooltip then modules.game_itemtooltip.clearMarket() end
  if notify == nil then notify = true end
  if not marketWindow:isHidden() then
    marketWindow:hide()
    marketWindow:unlock()
    modules.game_interface.getRootPanel():focus()
    listedOffers = {}
    clearMyOffers()
    Market.reset()
    if notify then
      MarketProtocol.sendMarketLeave()
    end
  end
end

function Market.updateCurrentItems()
  if not categoryList or not categoryList:getCurrentOption() then 
    return 
  end
  local id = getMarketCategoryId(categoryList:getCurrentOption().text)
  if id == MarketCategory.MetaWeapons then
    id = getMarketCategoryId(subCategoryList:getCurrentOption().text)
  end
  Market.loadMarketItems(id)
end

function Market.resetCreateOffer(resetFee)
  priceEdit:setMaximum(math.floor(MarketMaxPrice / droppedAmount))
  priceEdit:setValue(1, true)
  if resetFee then clearFee() else Market.updateListingPrice() end
end

function Market.refreshItemsWidget(selectItem)
  local selectItem = selectItem or 0
  itemsPanel = browsePanel:recursiveGetChildById('itemsPanel')

  local layout = itemsPanel:getLayout()
  layout:disableUpdates()

  itemsPanel:destroyChildren()

  if radioItemSet then
    radioItemSet:destroy()
  end
  radioItemSet = UIRadioGroup.create()

  local select = nil
  for i = 1, #currentItems do
    local item = currentItems[i]
    local itemBox = g_ui.createWidget('MarketItemBox', itemsPanel)
    itemBox.onCheckChange = Market.onItemBoxChecked
    itemBox.item = item

    if selectItem > 0 and item.marketData.tradeAs == selectItem then
      select = itemBox
      selectItem = 0
    end

    local itemWidget = itemBox:getChildById('item')
    itemWidget:setItem(item.displayItem)

    if item.offer then
      itemWidget:setText(tostring(item.offer:getAmount()))
      bindOfferTooltip(itemBox, item.offer)
      if refreshItemFrame then refreshItemFrame(itemWidget) end
    end

    radioItemSet:addWidget(itemBox)
  end

  if select then
    radioItemSet:selectWidget(select, false)
  end

  layout:enableUpdates()
  layout:update()
end

function Market.refreshOffers()
  if mainTabBar:getCurrentTab() == mainTabBar:getTab(tr('My Offers')) then
    if offersTabBar:getCurrentTab() == myOfferHistoryTab then Market.refreshMyOffersHistory()
    else Market.refreshMyOffers() end
  else
    createOfferButton:setEnabled(droppedItem ~= nil and dropToken ~= nil and not listingPending)
    MarketProtocol.sendMarketBrowse(0)
  end
end

local function requestSnapshotPage(after)
  local protocol = g_game.getProtocolGame()
  if protocol then protocol:sendExtendedJSONOpcode(61, {action='marketList', key=snapshotKey, kind=snapshotKind, after=after}) end
end

local function refreshSnapshots(kind)
  clearMyOffers()
  snapshotSerial = snapshotSerial + 1
  snapshotKey, snapshotKind = 'market-list:' .. snapshotSerial, kind
  snapshotOffers = {}
  requestSnapshotPage()
end

function Market.refreshMyOffers()
  refreshSnapshots('own')
end

function Market.refreshMyOffersHistory()
  refreshSnapshots('history')
end

function Market.onSnapshotList(data)
  if data.key ~= snapshotKey or data.kind ~= snapshotKind then return end
  if data.entry then
    local entry = data.entry
    local item = Item.create(entry.info.clientId)
    item:setCustomAttribute(1, entry.info.frameCode or 0)
    local var = data.kind == 'history' and MarketRequest.MyHistory or MarketRequest.MyOffers
    local state = entry.state == 255 and MarketOfferState.Accepted or (entry.state or MarketOfferState.Active)
    local offer = MarketOffer.new({entry.timestamp,entry.counter},entry.sale,item,entry.amount,entry.price,'',state,var)
    offer.tooltipInfo, offer.tooltipKey = entry.info, data.kind .. ':' .. entry.id
    table.insert(snapshotOffers,offer)
  elseif data.done then
    if data.more then requestSnapshotPage(data.after); return end
    if snapshotKind == 'history' then updateHistoryOffers(snapshotOffers) else updateOffers(snapshotOffers) end
  end
end


function Market.loadMarketItems(category)
  if not searchEdit then return end
  currentItems = {}
  local searchFilter = searchEdit:getText()
  if #searchFilter > 0 and filterButtons[MarketFilters.SearchAll]:isChecked() then category = MarketCategory.All end
  for _, offer in ipairs(listedOffers) do
    local item = offer:getItem()
    local entry = {displayItem=item, thingType=g_things.getThingType(item:getId(), ThingCategoryItem), marketData=item:getMarketData(), offer=offer}
    if isItemValid(entry, category, searchFilter) then table.insert(currentItems, entry) end
  end
  Market.refreshItemsWidget()
  Market.renderListedOffers()
end

function Market.renderListedOffers()
  if offersCountLabel then offersCountLabel:setText(#currentItems .. (#currentItems == 1 and ' offer' or ' offers')) end
  if emptyOffersLabel then
    emptyOffersLabel:setVisible(#currentItems == 0)
    emptyOffersLabel:setText(#listedOffers == 0 and 'No items listed yet.\nDrag an item below to create an offer.' or 'No offers match your filters.\nTry another category or search.')
  end
  sellOfferTable:clearData()
  sellOfferTable:toggleSorting(false)
  selectedOffer[MarketAction.Buy] = nil
  buyButton:setEnabled(false)
  for _, entry in ipairs(currentItems) do
    local offer = entry.offer
    local row = sellOfferTable:addRow({
      {text=offer.name}, {text=rarityNames[offer.rarity] or 'Common'},
      {text=offer:getPlayer()}, {text=offer:getAmount()},
      {text=comma_value(offer:getPrice()), sortvalue=offer:getPrice()},
      {text=os.date('%H:%M %d/%m', offer:getTimeStamp()), sortvalue=offer:getTimeStamp()}
    }, 26)
    row.ref = offer:getId()
    row.tooltipOffer = offer
    decorateOfferRow(row, offer, 1)
    for column, cell in ipairs(row:getChildren()) do
      cell:setColor(column <= 2 and (rarityColors[offer.rarity] or '#cccccc') or (column == 5 and '#e2cfa3' or '#b8c4d0'))
    end
  end
  sellOfferTable:setSorting(5, TABLE_SORTING_ASC)
  sellOfferTable:sort()
  if modules.game_itemtooltip then
    local visibleOffers = {}
    for i = 1, math.min(#sellOfferTable.rows, 32) do
      visibleOffers[i] = sellOfferTable.rows[i].tooltipOffer
    end
    modules.game_itemtooltip.prefetchMarket(visibleOffers)
  end
end

function Market.onListedOffers(offers, first, last)
  if first then
    listedOffers = {}
    catalogueSerial = catalogueSerial + 1
    if modules.game_itemtooltip then modules.game_itemtooltip.clearMarket() end
  end
  for _, offer in ipairs(offers) do
    offer.tooltipKey = 'market:' .. catalogueSerial .. ':' .. offer:getTimeStamp() .. ':' .. offer:getCounter()
    table.insert(listedOffers, offer)
  end
  if last then Market.updateCurrentItems() end
end

function Market.dropItem(widget, source)
  if listingPending then return true end
  local item = source and source.currentDragThing
  if not item or not item:isItem() then return false end
  local pos = item:getPosition()
  if not pos or pos.x ~= 65535 then
    Market.displayMessage('Drag an item from your inventory, backpack or depot.')
    return true
  end
  local data = item:getMarketData()
  if not data or not data.tradeAs or data.tradeAs == 0 then
    Market.displayMessage('This item cannot be listed on the market.')
    return true
  end
  droppedItem = item
  droppedAmount = item:isStackable() and item:getCount() or 1
  droppedRarity = 0
  selectedItem.item = {displayItem=item, thingType=g_things.getThingType(item:getId(), ThingCategoryItem), marketData=data}
  selectedItem:setItem(item)
  if refreshItemFrame then refreshItemFrame(selectedItem) end
  selectedItem:setText(droppedAmount > 1 and tostring(droppedAmount) or '')
  nameLabel:setText('Checking item...')
  nameLabel:setColor('#cdd7e1')
  listingHintLabel:setText('Preparing your item for sale')
  if modules.game_itemtooltip then modules.game_itemtooltip.setItemPreview(dropArea, item) end
  dropToken = nil
  dropRequestId = dropRequestId + 1
  Market.enableCreateOffer(false)
  Market.resetCreateOffer()
  MarketProtocol.sendMarketCreateItemOffer(item, droppedAmount, 1, 0, dropRequestId, '', true)
  return true
end

function Market.onItemPreview(requestId, data, errorMessage)
  if requestId ~= dropRequestId or not droppedItem then return end
  if not data then
    Market.clearSelectedItem()
    Market.displayMessage(errorMessage)
    return
  end
  dropToken = data.token
  droppedRarity = data.rarity
  nameLabel:setText(data.name)
  nameLabel:setColor(rarityColors[data.rarity] or '#cccccc')
  selectedItem:removeTooltip()
  nameLabel:removeTooltip()
  Market.updateListingPrice()
  Market.enableCreateOffer(true)
end

function Market.createNewOffer()
  if not droppedItem or not dropToken or listingPending then return end
  local price, amount = priceEdit:getValue(), droppedAmount
  if price < 1 or amount < 1 or price * amount > MarketMaxPrice then
    Market.displayMessage('Invalid amount or price.')
    return
  end
  updateFee(price, amount)
  if information.balance < fee then Market.displayMessage('Not enough gold for the market fee.'); return end
  MarketProtocol.sendMarketCreateItemOffer(droppedItem, amount, price, anonymous:isChecked() and 1 or 0, dropRequestId, dropToken)
  listingPending = true
  Market.enableCreateOffer(false)
end

function Market.acceptMarketOffer(amount, timestamp, counter)
  if timestamp > 0 and amount > 0 then
    MarketProtocol.sendMarketAcceptOffer(timestamp, counter, amount)
    Market.refreshOffers()
  end
end

function Market.onItemBoxChecked(widget)
  if widget:isChecked() then
    updateSelectedItem(widget)
  end
end

-- protocol callback functions

function Market.onMarketEnter(depotItems, offers, balance, vocation, items)
  if not loaded or (items and #items > 0) then
    initMarketItems(items)
    loaded = true
  end

  updateBalance(balance)
  averagePrice = 0

  information.totalOffers = offers
  local player = g_game.getLocalPlayer()
  if player then
    information.player = player
  end
  if vocation == -1 then
    if player then
      information.vocation = player:getVocation()
    end
  else
    -- vocation must be compatible with < 950
    information.vocation = vocation
  end

  -- set list of depot items
  information.depotItems = depotItems

  for i = 1, #marketItems[MarketCategory.TibiaCoins] do
    local item = marketItems[MarketCategory.TibiaCoins][i].displayItem
    depotItems[item:getId()] = tibiaCoins
  end
  
  Market.clearSelectedItem()
  MarketProtocol.sendMarketBrowse(0)

  if g_game.isOnline() then
  --  marketWindow:lock()
    marketWindow:show()
  end
end

function Market.onMarketLeave()
  Market.close(false)
end

function Market.onMarketDetail(itemId, descriptions, purchaseStats, saleStats)
  -- Kept for protocol compatibility; item details are shown in the full tooltip.
end

function Market.onMarketBrowse(offers, offersType)
  if snapshotKey and (offersType == MarketRequest.MyOffers or offersType == MarketRequest.MyHistory) then return end
  if offersType == MarketRequest.MyHistory then
    updateHistoryOffers(offers)
  elseif offersType == MarketRequest.MyOffers then
    updateOffers(offers)
  end
end

function Market.onCoinBalance(coins, transferableCoins)
  tibiaCoins = coins
  if not marketItems[MarketCategory.TibiaCoins] then return end
  for i = 1, #marketItems[MarketCategory.TibiaCoins] do
    local item = marketItems[MarketCategory.TibiaCoins][i].displayItem
    information.depotItems[item:getId()] = tibiaCoins
  end  
end
