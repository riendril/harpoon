local Logger = require("harpoon.logger")
local utils = require("harpoon.utils")
local Extensions = require("harpoon.extensions")

local function guess_length(arr)
    local last_known = #arr
    for i = 1, 20 do
        if arr[i] ~= nil and last_known < i then
            last_known = i
        end
    end

    return last_known
end

local function determine_length(arr, previous_length)
    local idx = 0
    for i = previous_length, 1, -1 do
        if arr[i] ~= nil then
            idx = i
            break
        end
    end
    return idx
end

local function _find_file_index_normalized(items, length, file_path)
    if not items or #items == 0 or not file_path or file_path == "" then
        return nil
    end

    local normalized_search_path = utils.normalize_path(file_path)
    if normalized_search_path == "" then
        return nil
    end

    for i = 1, length do
        local item = items[i]
        if item and item.value and item.value ~= "" then
            local normalized_item_path = utils.normalize_path(item.value)
            if normalized_item_path == normalized_search_path then
                return i
            end
        end
    end
    return nil
end

--- @class HarpoonNavOptions
--- @field ui_nav_wrap? boolean

---@param items any[]
---@param element any
---@param config HarpoonPartialConfigItem?
local function index_of(items, length, element, config)
    local equals = config and config.equals
        or function(a, b)
            return a == b
        end
    local index = -1
    for i = 1, length do
        local item = items[i]
        if equals(element, item) then
            index = i
            break
        end
    end

    return index
end

---@param arr any[]
---@param value any
---@return number
local function prepend_to_array(arr, value)
    local idx = 1
    local prev = value
    while true do
        local curr = arr[idx]
        arr[idx] = prev
        if curr == nil then
            break
        end
        prev = curr
        idx = idx + 1
    end
    return idx
end

--- @class HarpoonItem
--- @field value string
--- @field context any

--- @class HarpoonList
--- @field config HarpoonPartialConfigItem
--- @field name string
--- @field _length number
--- @field _index number
--- @field items HarpoonItem[]
local HarpoonList = {}

HarpoonList.__index = HarpoonList
function HarpoonList:new(config, name, items)
    items = items or {}
    return setmetatable({
        items = items,
        config = config,
        name = name,
        _length = guess_length(items),
        _index = 1,
    }, self)
end

---@return number
function HarpoonList:length()
    return self._length
end

function HarpoonList:clear()
    self.items = {}
    self._length = 0
end

---@param item? HarpoonListItem
---@return HarpoonList
function HarpoonList:append(item)
    print("APPEND IS DEPRECATED -- PLEASE USE `add`")
    return self:add(item)
end

---@param idx number
---@param item? HarpoonListItem
function HarpoonList:replace_at(idx, item)
    item = item or self.config.create_list_item(self.config)
    local current_idx = index_of(self.items, self._length, item, self.config)

    self.items[idx] = item

    if current_idx ~= idx then
        self.items[current_idx] = nil
    end

    if idx > self._length then
        self._length = idx
    else
        self._length = determine_length(self.items, self._length)
    end

    Extensions.extensions:emit(
        Extensions.event_names.REPLACE,
        { list = self, item = item, idx = idx }
    )
end

---@param item? HarpoonListItem
function HarpoonList:add(item)
    item = item or self.config.create_list_item(self.config)

    local index = index_of(self.items, self._length, item, self.config)
    Logger:log("HarpoonList:add", { item = item, index = index })

    if index == -1 then
        local idx = self._length + 1
        for i = 1, self._length + 1 do
            if self.items[i] == nil then
                idx = i
                break
            end
        end

        self.items[idx] = item
        if idx > self._length then
            self._length = idx
        end

        Extensions.extensions:emit(
            Extensions.event_names.ADD,
            { list = self, item = item, idx = idx }
        )
    end

    return self
end

---@return HarpoonList
function HarpoonList:prepend(item)
    item = item or self.config.create_list_item(self.config)
    local index = index_of(self.items, self._length, item, self.config)
    Logger:log("HarpoonList:prepend", { item = item, index = index })
    if index == -1 then
        local stop_idx = prepend_to_array(self.items, item)
        if stop_idx > self._length then
            self._length = stop_idx
        end

        Extensions.extensions:emit(
            Extensions.event_names.ADD,
            { list = self, item = item, idx = 1 }
        )
    end

    return self
end

---@return HarpoonList
function HarpoonList:remove(item)
    item = item or self.config.create_list_item(self.config)
    for i = 1, self._length do
        local v = self.items[i]
        if self.config.equals(v, item) then
            Logger:log("HarpoonList:remove", { item = item, index = i })
            self.items[i] = nil
            if i == self._length then
                self._length = determine_length(self.items, self._length)
            end
            Extensions.extensions:emit(
                Extensions.event_names.REMOVE,
                { list = self, item = item, idx = i }
            )
            break
        end
    end
    return self
end

---@return HarpoonList
function HarpoonList:remove_at(index)
    if self.items[index] then
        Logger:log(
            "HarpoonList:removeAt",
            { item = self.items[index], index = index }
        )
        self.items[index] = nil
        if index == self._length then
            self._length = determine_length(self.items, self._length)
        end
        Extensions.extensions:emit(
            Extensions.event_names.REMOVE,
            { list = self, item = self.items[index], idx = index }
        )
    end
    return self
end

function HarpoonList:remove_duplicates()
    if not self.items or #self.items <= 1 then
        return
    end

    local paths_seen = {}
    local to_remove = {}

    for i, item in ipairs(self.items) do
        if item and item.value and item.value ~= "" then
            local normalized_path = utils.normalize_path(item.value)
            if paths_seen[normalized_path] then
                table.insert(to_remove, i)
            else
                paths_seen[normalized_path] = i
            end
        end
    end

    if #to_remove > 0 then
        local new_items = {}
        for i, item in ipairs(self.items) do
            local should_remove = false
            for _, remove_idx in ipairs(to_remove) do
                if i == remove_idx then
                    should_remove = true
                    break
                end
            end
            if not should_remove then
                table.insert(new_items, vim.deepcopy(item))
            end
        end

        self:clear()
        for _, item in ipairs(new_items) do
            self:add(item)
        end
    end
end

function HarpoonList:smart_assign(target_index, item)
    self:remove_duplicates()

    item = item or self.config.create_list_item(self.config)
    local current_file = item.value

    local new_items = {}
    for _, i in ipairs(self.items) do
        table.insert(new_items, vim.deepcopy(i))
    end

    local current_file_index = index_of(new_items, #new_items, item, self.config)

    local target_exists = target_index <= #new_items and new_items[target_index] ~= nil

    if current_file_index == -1 then
        -- not in list
        if not target_exists then
            while #new_items < target_index - 1 do
                table.insert(new_items, { value = "", context = { row = 1, col = 0 } }) -- placeholder
            end
            table.insert(new_items, item)
        else
            local replaced_file = new_items[target_index]
            new_items[target_index] = item
            if replaced_file and replaced_file.value ~= "" and utils.normalize_path(replaced_file.value) ~= utils.normalize_path(current_file) then
                table.insert(new_items, replaced_file)
            end
        end
    else
        -- in list
        if current_file_index == target_index then
            -- do nothing
            return
        else
            if target_exists then
                -- swap
                local target_file = new_items[target_index]
                new_items[target_index] = item
                new_items[current_file_index] = target_file
            else
                -- move
                while #new_items < target_index - 1 do
                    table.insert(new_items, { value = "", context = { row = 1, col = 0 } }) -- placeholder
                end
                table.insert(new_items, item)
                table.remove(new_items, current_file_index)
            end
        end
    end

    local final_items = {}
    for _, i in ipairs(new_items) do
        if i and i.value and i.value ~= "" then
            table.insert(final_items, i)
        end
    end

    self:clear()
    for _, i in ipairs(final_items) do
        self:add(i)
    end
end

function HarpoonList:get(index)
    return self.items[index]
end

function HarpoonList:get_by_value(value)
    local index = index_of(self.items, self._length, value, {
        equals = function(element, item)
            if item == nil then
                return false
            end
            return element == item.value
        end,
    })
    if index == -1 then
        return nil
    end
    return self.items[index], index
end

--- much inefficiencies.  dun care
---@param displayed string[]
---@param length number
function HarpoonList:resolve_displayed(displayed, length)
    local new_list = {}

    local list_displayed = self:display()

    local change = 0
    for i = 1, self._length do
        local v = self.items[i]
        local index = index_of(displayed, self._length, v)
        if index == -1 then
            change = change + 1
        end
    end

    for i = 1, length do
        local v = displayed[i]
        local index = index_of(list_displayed, self._length, v)
        if utils.is_white_space(v) then
            new_list[i] = nil
        elseif index == -1 then
            new_list[i] = self.config.create_list_item(self.config, v)
            change = change + 1
        else
            local index_in_new_list =
                index_of(new_list, length, self.items[index], self.config)

            if index_in_new_list == -1 then
                new_list[i] = self.items[index]
            end

            if index ~= i then
                change = change + 1
            end
        end
    end

    self.items = new_list
    self._length = length
    if change > 0 then
        Extensions.extensions:emit(Extensions.event_names.LIST_CHANGE)
    end
end

function HarpoonList:select(index, options)
    local item = self.items[index]
    if item or self.config.select_with_nil then
        Extensions.extensions:emit(
            Extensions.event_names.SELECT,
            { list = self, item = item, idx = index }
        )
        self.config.select(item, self, options)
    end
end

---
--- @param opts? HarpoonNavOptions
function HarpoonList:next(opts)
    opts = opts or {}

    self._index = self._index + 1
    if self._index > self._length then
        if opts.ui_nav_wrap then
            self._index = 1
        else
            self._index = self._length
        end
    end

    self:select(self._index)
end

---
--- @param opts? HarpoonNavOptions
function HarpoonList:prev(opts)
    opts = opts or {}

    self._index = self._index - 1
    if self._index < 1 then
        if opts.ui_nav_wrap then
            self._index = #self.items
        else
            self._index = 1
        end
    end

    self:select(self._index)
end

--- @return string[]
function HarpoonList:display()
    local out = {}
    for i = 1, self._length do
        local v = self.items[i]
        out[i] = v == nil and "" or self.config.display(v)
    end

    return out
end

--- @return string[]
function HarpoonList:encode()
    local out = {}
    for k, v in pairs(self.items) do
        out[k] = self.config.encode(v)
    end

    return out
end

--- @return HarpoonList
--- @param list_config HarpoonPartialConfigItem
--- @param name string
--- @param items string[]
function HarpoonList.decode(list_config, name, items)
    local list_items = {}
    for k, item in pairs(items) do
        list_items[k] = item ~= vim.NIL and list_config.decode(item) or nil
    end

    return HarpoonList:new(list_config, name, list_items)
end

return HarpoonList
