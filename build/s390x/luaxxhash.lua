local ffi = require('ffi')
local bit = require('bit')

local rotl, xor, shr = bit.rol, bit.bxor, bit.rshift
local bor, lshift = bit.bor, bit.lshift
local uint32_t = ffi.typeof("uint32_t")
local is_be = ffi.abi("be")

-- Prime constants
local P1 = uint32_t(0x9E3779B1)
local P2 = uint32_t(0x85EBCA77)
local P3 = (0xC2B2AE3D)
local P4 = (0x27D4EB2F)
local P5 = (0x165667B1)

local function mmul(a, b)
	local type = 'uint32_t'
	return tonumber(ffi.cast(type, ffi.cast(type, a) * ffi.cast(type, b)))
end

-- xxHash reads input little-endian; on big-endian hosts (e.g. s390x) a native
-- uint32 word read byte-swaps the data, so assemble the LE word from bytes.
local function rd32(words, bytes, n)
	if is_be then
		local bi = n * 4
		return uint32_t(bor(bytes[bi], lshift(bytes[bi+1], 8), lshift(bytes[bi+2], 16), lshift(bytes[bi+3], 24)))
	end
	return words[n]
end

local function xxhash32(data, len, seed)
	seed, len = seed or 0, len or #data
	local i,n = 0, 0
	local bytes = ffi.cast( 'const uint8_t*', data)
	local words = ffi.cast('const uint32_t*', data)

	local h32
	if len >= 16 then
		local limit = len - 16
		local v = ffi.new("uint32_t[4]")
		v[0], v[1] = seed + P1 + P2, seed + P2
		v[2], v[3] = seed, seed - P1
		while i <= limit do
			for j=0, 3 do
				v[j] = v[j] + rd32(words, bytes, n) * P2
				v[j] = rotl(v[j], 13); v[j] = v[j] * P1
				i = i + 4; n = n + 1
			end
		end
		h32 = rotl(v[0], 1) + rotl(v[1], 7) + rotl(v[2], 12) + rotl(v[3], 18)
	else
		h32 = seed + P5
	end
	h32 = h32 + len

	local limit = len - 4
	while i <= limit do
		h32 = (h32 + mmul(rd32(words, bytes, n), P3))
		h32 = mmul(rotl(h32, 17), P4)
		i = i + 4; n = n + 1
	end

	while i < len do
		h32 = h32 + mmul(bytes[i], P5)
		h32 = mmul(rotl(h32, 11), P1)
		i = i + 1
	end

	h32 = xor(h32, shr(h32, 15))
	h32 = mmul(h32, P2)
	h32 = xor(h32, shr(h32, 13))
	h32 = mmul(h32, P3)
	return tonumber(ffi.cast("uint32_t", xor(h32, shr(h32, 16))))
end

return xxhash32
