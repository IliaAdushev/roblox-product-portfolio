--!strict
-- Ограничение частоты запросов (token bucket): не больше rate в секунду, с запасом burst.

export type RateLimiter = {
	allow: (self: RateLimiter, key: any) -> boolean,
	forget: (self: RateLimiter, key: any) -> (),
}

local RateLimiter = {}

function RateLimiter.new(rate: number, burst: number): RateLimiter
	local buckets: { [any]: { tokens: number, last: number } } = {}

	local limiter = {}

	function limiter.allow(_self: RateLimiter, key: any): boolean
		local now = os.clock()
		local bucket = buckets[key]
		if not bucket then
			bucket = { tokens = burst, last = now }
			buckets[key] = bucket
		end
		bucket.tokens = math.min(burst, bucket.tokens + (now - bucket.last) * rate)
		bucket.last = now
		if bucket.tokens < 1 then
			return false
		end
		bucket.tokens -= 1
		return true
	end

	function limiter.forget(_self: RateLimiter, key: any)
		buckets[key] = nil
	end

	return (limiter :: any) :: RateLimiter
end

return RateLimiter
