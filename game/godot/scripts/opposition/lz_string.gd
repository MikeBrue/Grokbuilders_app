class_name LZString
extends RefCounted
## Port of lz-string's compressToEncodedURIComponent / decompressFromEncodedURIComponent so that
## share codes are interchangeable with the web version. Works on UTF-16 code units like JS.
## Dictionary keys encode each code unit u as the code point 0xF0000 + u (always a valid char).

const KEY := "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+-$"
const OFF := 0xF0000


static func _units(s: String) -> PackedInt32Array:
	var buf: PackedByteArray = s.to_utf16_buffer()
	var out := PackedInt32Array()
	out.resize(buf.size() / 2)
	for i: int in out.size():
		out[i] = buf[2 * i] | (buf[2 * i + 1] << 8)
	return out


static func _from_units(units: PackedInt32Array) -> String:
	var buf := PackedByteArray()
	buf.resize(units.size() * 2)
	for i: int in units.size():
		buf[2 * i] = units[i] & 0xFF
		buf[2 * i + 1] = (units[i] >> 8) & 0xFF
	return buf.get_string_from_utf16()


class _Out:
	var data: PackedStringArray = []
	var val: int = 0
	var pos: int = 0

	func put(bit: int) -> void:
		val = (val << 1) | bit
		if pos == 5:
			pos = 0
			data.append(LZString.KEY[val])
			val = 0
		else:
			pos += 1

	func put_bits(value: int, nbits: int) -> void:
		var v: int = value
		for _i: int in nbits:
			put(v & 1)
			v = v >> 1


static func compress_uri(input: String) -> String:
	var units: PackedInt32Array = _units(input)
	var dict: Dictionary = {}
	var to_create: Dictionary = {}
	var w: String = ""
	var enlarge_in: int = 2
	var dict_size: int = 3
	var num_bits: int = 2
	var o := _Out.new()
	for u: int in units:
		var c: String = String.chr(OFF + u)
		if not dict.has(c):
			dict[c] = dict_size
			dict_size += 1
			to_create[c] = true
		var wc: String = w + c
		if dict.has(wc):
			w = wc
			continue
		var r: Array = _emit_w(o, w, dict, to_create, num_bits, enlarge_in)
		num_bits = r[0]
		enlarge_in = r[1]
		dict[wc] = dict_size
		dict_size += 1
		w = c
	if w != "":
		var r2: Array = _emit_w(o, w, dict, to_create, num_bits, enlarge_in)
		num_bits = r2[0]
		enlarge_in = r2[1]
	o.put_bits(2, num_bits)
	while true:
		o.val = o.val << 1
		if o.pos == 5:
			o.data.append(KEY[o.val])
			break
		o.pos += 1
	return "".join(o.data)


## Emits w; returns [num_bits, enlarge_in].
static func _emit_w(o: _Out, w: String, dict: Dictionary, to_create: Dictionary, num_bits_in: int, enlarge_in_in: int) -> Array:
	var num_bits: int = num_bits_in
	var enlarge_in: int = enlarge_in_in
	if to_create.has(w):
		var code: int = w.unicode_at(0) - OFF
		if code < 256:
			o.put_bits(0, num_bits)
			o.put_bits(code, 8)
		else:
			o.put_bits(1, num_bits)
			o.put_bits(code, 16)
		enlarge_in -= 1
		if enlarge_in == 0:
			enlarge_in = 1 << num_bits
			num_bits += 1
		to_create.erase(w)
	else:
		o.put_bits(int(dict[w]), num_bits)
	enlarge_in -= 1
	if enlarge_in == 0:
		enlarge_in = 1 << num_bits
		num_bits += 1
	return [num_bits, enlarge_in]


class _In:
	var input: String
	var val: int = 0
	var position: int = 32
	var index: int = 1

	func _init(s: String) -> void:
		input = s
		val = _value(0)

	func _value(i: int) -> int:
		if i >= input.length():
			return 0
		return maxi(0, LZString.KEY.find(input[i]))

	func read(nbits: int) -> int:
		var bits: int = 0
		var power: int = 1
		var maxpower: int = 1 << nbits
		while power != maxpower:
			var resb: int = val & position
			position = position >> 1
			if position == 0:
				position = 32
				val = _value(index)
				index += 1
			if resb > 0:
				bits |= power
			power = power << 1
		return bits


## Returns "" for an empty stream and null-equivalent "\u0000ERR" on corrupt data.
static func decompress_uri(input_raw: String) -> Variant:
	if input_raw == "":
		return null
	var input: String = input_raw.replace(" ", "+")
	var length: int = input.length()
	var inp := _In.new(input)
	var dictionary: Array = [0, 1, 2]
	var enlarge_in: int = 4
	var dict_size: int = 4
	var num_bits: int = 3
	var c: PackedInt32Array
	match inp.read(2):
		0:
			c = PackedInt32Array([inp.read(8)])
		1:
			c = PackedInt32Array([inp.read(16)])
		_:
			return ""
	dictionary.append(c)
	var w: PackedInt32Array = c
	var result := PackedInt32Array()
	result.append_array(c)
	while true:
		if inp.index > length:
			return ""
		var cc: int = inp.read(num_bits)
		match cc:
			0:
				dictionary.append(PackedInt32Array([inp.read(8)]))
				dict_size += 1
				cc = dict_size - 1
				enlarge_in -= 1
			1:
				dictionary.append(PackedInt32Array([inp.read(16)]))
				dict_size += 1
				cc = dict_size - 1
				enlarge_in -= 1
			2:
				return _from_units(result)
		if enlarge_in == 0:
			enlarge_in = 1 << num_bits
			num_bits += 1
		var entry: PackedInt32Array
		if cc < dictionary.size() and cc >= 3:
			entry = dictionary[cc]
		elif cc == dict_size:
			entry = w.duplicate()
			entry.append(w[0])
		else:
			return null
		result.append_array(entry)
		var ne: PackedInt32Array = w.duplicate()
		ne.append(entry[0])
		dictionary.append(ne)
		dict_size += 1
		enlarge_in -= 1
		w = entry
		if enlarge_in == 0:
			enlarge_in = 1 << num_bits
			num_bits += 1
	return null
