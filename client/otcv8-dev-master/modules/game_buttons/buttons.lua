buttonsWindow = nil
contentsPanel = nil

-- Retro keeps these buttons in Controls. Flash leaves them in the top menu.
-- This module loads before Controls, so its own window is a temporary holder
-- only for Retro; attachTo() moves the collected buttons once Controls exists.
attachedPanel = nil

local function usesTopBar()
  return g_resources.getLayout() == 'mobile'
end

local function targetPanel()
  if attachedPanel then
    return attachedPanel
  end
  if buttonsWindow and buttonsWindow.forceOpen and contentsPanel then
    return contentsPanel.buttons
  end
  return nil
end

-- Wolane przez game_inventory zaraz po zbudowaniu okna Controls.
function attachTo(panel)
  if usesTopBar() then return end
  if not panel or attachedPanel == panel then
    return
  end

  local holder = contentsPanel and contentsPanel.buttons
  if holder then
    for _, button in ipairs(holder:getChildren()) do
      button:setParent(panel)
    end
  end

  attachedPanel = panel
  -- Poczekalnia zrobila swoje - kasujemy ja. close() by nie wystarczylo: w layoucie
  -- retro okno ma forceOpen, wiec UIMiniWindow:close() wychodzi od razu i puste okno
  -- zostawalo w panelu bocznym jako niewidoczny, ale dajacy sie przeciagac pasek.
  if buttonsWindow then
    buttonsWindow:destroy()
    buttonsWindow = nil
    contentsPanel = nil
  end
  updateOrder()
end

function init()
  -- Flash keeps game buttons on the top bar. The helper window is only used by
  -- Retro, where those buttons still live in a side panel.
  if usesTopBar() then return end
  buttonsWindow = g_ui.loadUI('buttons', modules.game_interface.getRightPanel())
  buttonsWindow:disableResize()
  buttonsWindow:setup()
  contentsPanel = buttonsWindow.contentsPanel
  if not buttonsWindow.forceOpen or not contentsPanel.buttons then
    buttonsWindow:close()
  end
end

function terminate()
  -- Okna moze juz nie byc: attachTo() kasuje je po przeniesieniu guzikow.
  if buttonsWindow then
    buttonsWindow:destroy()
    buttonsWindow = nil
  end
end

function takeButtons(buttons)
  if usesTopBar() then return end
  if not targetPanel() then return end
  for i, button in ipairs(buttons) do
    takeButton(button, true)
  end
  updateOrder()
end

function takeButton(button, dontUpdateOrder)
  if usesTopBar() then return end
  local panel = targetPanel()
  if not panel then return end
  button:setParent(panel)
  if not dontUpdateOrder then
    updateOrder()
  end
end

function updateOrder()
   local panel = targetPanel()
   if not panel then return end

   local children = panel:getChildren()
   table.sort(children, function(a, b)
    return (a.index or 1000) < (b.index or 1000)
   end)
   panel:reorderChildren(children)

   -- Wysokosc dobiera okno Controls, wiec podnosimy ja tylko we wlasnej poczekalni.
   if attachedPanel then return end

   local visibleCount = 0
   for _, child in ipairs(children) do
    if child:isVisible() then
      visibleCount = visibleCount + 1
    end
   end
   if visibleCount > 6 and buttonsWindow:getHeight() < 30 then
    buttonsWindow:setHeight(buttonsWindow:getHeight() + 22)
   end
end
