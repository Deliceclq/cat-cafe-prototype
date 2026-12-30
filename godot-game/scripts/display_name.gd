extends RefCounted
## Manager and cat names use the same rules on every input path.

const LIMIT := 6

static func clean(value: String) -> String:
	# Include full-width spaces from Chinese keyboards and invisible pasted text.
	return value.replace("\u3000", " ").replace("\u00a0", " ").replace("\u200b", "").strip_edges()

static func error(value: String) -> String:
	if value.is_empty():
		return "名字不能为空"
	if value.length() > LIMIT:
		return "名字最多 %d 个字" % LIMIT
	for i in value.length():
		var c := value.unicode_at(i)
		if c < 32 or (c >= 127 and c <= 159) or (c >= 0x2000 and c <= 0x200f) \
				or (c >= 0x2028 and c <= 0x202f) or (c >= 0x2060 and c <= 0x206f) or c == 0xfeff:
			return "请使用可见的文字"
	return ""
