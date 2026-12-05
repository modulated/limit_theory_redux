function onDef_Event(t, mt)
    local Event = t

    -- Add new events to the Event table, and give back their ids by name
    -- (typed in meta_manual/EventExt.lua). Fail if an event already exists.
    t.AddEvents = function(newEvents)
        local added = {}
        if type(newEvents) ~= 'table' then
            Log.Error("new events should be in a table")
            return added
        end

        local nextFreeId = Event.NextFreeId or Event.EngineEventsCount

        for _, newEvent in ipairs(newEvents) do
            if Event[newEvent] == nil then
                Event[newEvent] = nextFreeId
                added[newEvent] = nextFreeId
                nextFreeId = nextFreeId + 1
            else
                Log.Error("event '" .. newEvent .. "' already exists")
            end
        end

        Event.NextFreeId = nextFreeId
        return added
    end
end
