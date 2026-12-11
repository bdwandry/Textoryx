// NppMiniJson.h — the macOS replacement for the reference's bundled
// nlohmann/json.hpp (PowerEditor/src/json/json.hpp, 25 526 lines), used by
// FunctionListPanel::serialize (functionListPanel.cpp:200-271) for the
// `-export=functionList` result file and, since Phase 65, by the Plugins Admin
// index reader (pluginsAdmin.cpp:673-770 loadFromJson + :806-872 initFromJson).
//
// Tier-4 mapping (docs/PLATFORM_MAPPING.md): the port vendors no third-party
// JSON library (the About dialog's "nlohmann JSON included:" line is dropped
// for the same reason, NppAboutInfoDialogs.mm). Both sides of the API cover
// exactly the shapes the two callers touch:
//
// Writer — the document shape serialize writes is small and fixed (one object
// of strings, arrays of strings and arrays of objects), so the port implements
// that writer itself. The output is byte-identical to nlohmann's
// `operator<<` (== `dump(4)`):
//
//   * 4-space indent, one value per line, no trailing newline;
//   * object keys in ascending std::string order (nlohmann's default object
//     is std::map<std::string, json>);
//   * empty object/array print as {} / [] with no newline inside;
//   * ensure_ascii = false: only " \ and the C0 controls are escaped (\b \f
//     \n \r \t, else \u00XX), every other byte (UTF-8 included) is copied.
//
// Reader — nppJsonParse is a strict recursive-descent reader of RFC 8259 with
// nlohmann's two behaviours the plugin index depends on: a duplicate object key
// keeps the LAST value (std::map insert_or_assign), and a malformed document
// throws, so the caller's try/catch decides what to do with the file. Numbers
// and `null`/`true`/`false` are recognised (the index's `json::value_t` type
// checks need them) but a number's own text is kept verbatim instead of being
// round-tripped through double, which is all the port's two callers can ask of
// it — nlohmann prints the shortest round-trip form, and no port-side caller
// dumps a number at all.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#pragma once

#include <map>
#include <stdexcept>
#include <string>
#include <vector>

// nlohmann::json restricted to the types the two callers above touch.
class NppJsonValue
{
public:
	enum class Kind { Null, Bool, Number, String, Array, Object };

	NppJsonValue() = default;
	NppJsonValue(const std::string& s) : _kind(Kind::String), _string(s) {}   // NOLINT: json j = "str"
	NppJsonValue(const char* s) : _kind(Kind::String), _string(s) {}          // NOLINT: json j = "str"

	static NppJsonValue array()  { NppJsonValue v; v._kind = Kind::Array;  return v; }
	static NppJsonValue object() { NppJsonValue v; v._kind = Kind::Object; return v; }

	// json(nullptr) / json(bool) / json(number) — the reader builds these; the
	// writer never sees one, because no port-side caller dumps a scalar number.
	// A number keeps the literal text it was read from (see the header).
	static NppJsonValue nullValue()                { NppJsonValue v; v._kind = Kind::Null;   return v; }
	static NppJsonValue boolean(bool b)            { NppJsonValue v; v._kind = Kind::Bool;   v._string = b ? "true" : "false"; return v; }
	static NppJsonValue number(const std::string& literal) { NppJsonValue v; v._kind = Kind::Number; v._string = literal; return v; }

	Kind kind() const { return _kind; }

	// json::operator[](key) — inserts a null-less default (an array here, the
	// only container serialize touches through []) when the key is new.
	NppJsonValue& operator[](const std::string& key);
	// json::push_back(value) on an array.
	void push_back(const NppJsonValue& value);

	const std::string& stringRef() const { return _string; }
	const std::vector<NppJsonValue>& arrayRef() const { return _array; }
	const std::map<std::string, NppJsonValue>& objectRef() const { return _object; }
	std::vector<NppJsonValue>& arrayRef() { return _array; }
	std::map<std::string, NppJsonValue>& objectRef() { return _object; }

	// --- the reader-side accessors the plugin index uses --------------------
	// json::empty() — true for null, "" and every empty container.
	bool empty() const;
	// json::contains(key) — false on a non-object, like nlohmann.
	bool contains(const std::string& key) const;
	// json::at(key) — throws std::out_of_range when the key is missing, which is
	// what makes loadFromJson's "a mandatory property is missing → the plugin is
	// ignored" catch (...) fire (pluginsAdmin.cpp:761-767).
	const NppJsonValue& at(const std::string& key) const;
	// json::get<std::string>() / get<std::string>() on a non-string — nlohmann
	// throws type_error here; so does this.
	const std::string& stringAt() const;

private:
	Kind _kind = Kind::String;
	std::string _string;
	std::vector<NppJsonValue> _array;
	std::map<std::string, NppJsonValue> _object;
};

// nlohmann::json::dump(4) — the whole document as one UTF-8 string.
std::string nppJsonDump(const NppJsonValue& value, size_t indent = 4);

// nlohmann::json::parse(text) — the whole document. Throws std::runtime_error
// ("[json.parse] …", nlohmann's parse_error wording is not reproduced) when the
// text is not one valid JSON value, and std::out_of_range / std::logic_error for
// the misuse cases at() / stringAt() report.
NppJsonValue nppJsonParse(const std::string& text);
