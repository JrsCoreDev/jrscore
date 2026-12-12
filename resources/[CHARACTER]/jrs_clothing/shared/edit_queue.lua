-- JRS clothing edit scheduler. One worker serializes native writes; pending edits coalesce by key.
JRSClothing = JRSClothing or {}
local Queue = {}
Queue.__index = Queue

function JRSClothing.NewEditQueue(options)
    assert(type(options) == 'table' and type(options.spawn) == 'function', 'edit queue needs a scheduler')
    return setmetatable({ options = options, pending = {}, order = {}, head = 1, tail = 0,
        epoch = 0, running = false, applying = false }, Queue)
end

function Queue:DropPrefix(prefix)
    for key in pairs(self.pending) do
        if key:sub(1, #prefix) == prefix then self.pending[key] = nil end
    end
end

function Queue:Drain()
    while self.head <= self.tail do
        local job = self.order[self.head]
        self.order[self.head] = nil
        self.head = self.head + 1
        if self.pending[job.key] == job then
            self.pending[job.key] = nil
            local deadline = self.options.clock() + 3000
            while self.options.blocked() and self.options.clock() < deadline do self.options.wait(0) end
            if job.epoch == self.epoch then
                self.applying = true
                local ok, err = pcall(job.run)
                self.applying = false
                if not ok then self.options.report(job.key, err) end
            end
        end
    end
    self.order, self.head, self.tail, self.running = {}, 1, 0, false
end

function Queue:Push(key, run)
    if type(run) ~= 'function' then return end
    key = tostring(key or 'misc')
    local category = key:match('^model:(.+)$')
    if category then
        self:DropPrefix('var:' .. category)
        self:DropPrefix('tint:' .. category .. ':')
    end
    local job = self.pending[key]
    if job then job.run, job.epoch = run, self.epoch
    else
        job = { key = key, run = run, epoch = self.epoch }
        self.pending[key] = job
        self.tail = self.tail + 1
        self.order[self.tail] = job
    end
    if self.running then return end
    self.running = true
    self.options.spawn(function() self:Drain() end)
end

function Queue:Cancel()
    self.epoch = self.epoch + 1
    self.pending, self.order, self.head, self.tail = {}, {}, 1, 0
    return self.epoch
end

function Queue:WaitIdle(timeout)
    local deadline = self.options.clock() + (tonumber(timeout) or 3000)
    while self.running and self.options.clock() < deadline do self.options.wait(0) end
end
