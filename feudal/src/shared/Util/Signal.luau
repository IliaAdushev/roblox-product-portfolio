--!strict
-- Простой сигнал (событие) без BindableEvent: подписчики вызываются по очереди.

export type Signal<T...> = {
	connect: (self: Signal<T...>, fn: (T...) -> ()) -> () -> (),
	fire: (self: Signal<T...>, T...) -> (),
	_handlers: { (T...) -> () },
}

local Signal = {}
Signal.__index = Signal

function Signal.new<T...>(): Signal<T...>
	local self = setmetatable({ _handlers = {} }, Signal)
	return self :: any
end

function Signal.connect<T...>(self: Signal<T...>, fn: (T...) -> ()): () -> ()
	table.insert(self._handlers, fn)
	return function()
		local i = table.find(self._handlers, fn)
		if i then
			table.remove(self._handlers, i)
		end
	end
end

function Signal.fire<T...>(self: Signal<T...>, ...: T...)
	for _, fn in table.clone(self._handlers) do
		task.spawn(fn, ...)
	end
end

return Signal
