// NppMiniJson.cpp — see NppMiniJson.h. The layout mirrors nlohmann's
// serializer::dump step by step (open marker, per-element newline + indent,
// "key": value with a space only while indenting, closing newline + parent
// indent, close marker), so the two writers agree byte for byte.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#include "NppMiniJson.h"

#include <cstddef>
#include <string>

namespace {

// serializer::dump_escaped(text, ensure_ascii = false) — the subset of
// escapes that path produces: the six short escapes, \u00XX for the other
// C0 controls, everything else copied verbatim (nlohmann's hex digits are
// lowercase, json.hpp "0123456789abcdef").
void dumpEscaped(const std::string& text, std::string& out)
{
	static const char* hexDigits = "0123456789abcdef";

	for (const char c : text)
	{
		switch (c)
		{
			case '"':  out += "\\\""; break;
			case '\\': out += "\\\\"; break;
			case '\b': out += "\\b";  break;
			case '\f': out += "\\f";  break;
			case '\n': out += "\\n";  break;
			case '\r': out += "\\r";  break;
			case '\t': out += "\\t";  break;
			default:
			{
				const auto byte = static_cast<unsigned char>(c);
				if (byte < 0x20)
				{
					out += "\\u00";
					out += hexDigits[(byte >> 4) & 0x0F];
					out += hexDigits[byte & 0x0F];
				}
				else
					out += c;
			}
		}
	}
}

void dumpValue(const NppJsonValue& value, std::string& out, size_t indentStep, size_t currentIndent)
{
	switch (value.kind())
	{
		// The three reader-only kinds. No port-side caller ever dumps one (the
		// functionList export writes strings and containers only), so these
		// branches exist to keep the switch exhaustive.
		case NppJsonValue::Kind::Null:
			out += "null";
			return;

		case NppJsonValue::Kind::Bool:
			out += value.stringRef();	// "true" / "false", boolean()'s text
			return;

		case NppJsonValue::Kind::Number:
			out += value.stringRef();	// the literal as it was read
			return;

		case NppJsonValue::Kind::String:
		{
			out += '"';
			dumpEscaped(value.stringRef(), out);
			out += '"';
			return;
		}

		case NppJsonValue::Kind::Array:
		{
			const std::vector<NppJsonValue>& items = value.arrayRef();
			if (items.empty())
			{
				out += "[]";
				return;
			}

			out += '[';
			bool first = true;
			for (const auto& item : items)
			{
				if (first)
					first = false;
				else
					out += ',';
				out += '\n';
				// serializer::dump — current_indent is a level counter scaled by
				// indent_step, so a nested element rides its own depth, not the
				// step (json.hpp: current_indent += indent_step on entry).
				out.append(currentIndent + indentStep, ' ');
				dumpValue(item, out, indentStep, currentIndent + indentStep);
			}
			out += '\n';
			out.append(currentIndent, ' ');
			out += ']';
			return;
		}

		case NppJsonValue::Kind::Object:
		{
			const std::map<std::string, NppJsonValue>& items = value.objectRef();
			if (items.empty())
			{
				out += "{}";
				return;
			}

			out += '{';
			bool first = true;
			for (const auto& [key, item] : items)
			{
				if (first)
					first = false;
				else
					out += ',';
				out += '\n';
				out.append(currentIndent + indentStep, ' ');

				out += '"';
				dumpEscaped(key, out);
				out += '"';
				out += ':';
				out += ' ';

				dumpValue(item, out, indentStep, currentIndent + indentStep);
			}
			out += '\n';
			out.append(currentIndent, ' ');
			out += '}';
			return;
		}
	}
}

} // anonymous namespace

NppJsonValue& NppJsonValue::operator[](const std::string& key)
{
	// json::operator[] on a non-existent key inserts a null, which every
	// container operation below immediately turns into an array — the shape
	// serialize() uses. A fresh value defaults to that array here.
	std::map<std::string, NppJsonValue>::iterator it = _object.find(key);
	if (it == _object.end())
	{
		_kind = Kind::Object;
		it = _object.emplace(key, NppJsonValue::array()).first;
	}
	return it->second;
}

void NppJsonValue::push_back(const NppJsonValue& value)
{
	_kind = Kind::Array;
	_array.push_back(value);
}

std::string nppJsonDump(const NppJsonValue& value, size_t indent)
{
	std::string out;
	dumpValue(value, out, indent, 0);
	return out;
}

// --- the reader -------------------------------------------------------------

bool NppJsonValue::empty() const
{
	switch (_kind)
	{
		case Kind::Null:   return true;
		case Kind::Bool:   return false;
		case Kind::Number: return _string.empty();
		case Kind::String: return _string.empty();
		case Kind::Array:  return _array.empty();
		case Kind::Object: return _object.empty();
	}
	return true;
}

bool NppJsonValue::contains(const std::string& key) const
{
	return _kind == Kind::Object && _object.find(key) != _object.end();
}

const NppJsonValue& NppJsonValue::at(const std::string& key) const
{
	const std::map<std::string, NppJsonValue>::const_iterator it = _object.find(key);
	if (it == _object.end())
		throw std::out_of_range("[json.at] key '" + key + "' not found");
	return it->second;
}

const std::string& NppJsonValue::stringAt() const
{
	if (_kind != Kind::String)
		throw std::logic_error("[json.type] value is not a string");
	return _string;
}

namespace {

// The reader's cursor. nlohmann splits its failures into parse_error (bad text)
// and type_error (wrong kind); the callers only ever catch `...`, so the port
// uses std::runtime_error for the first and std::logic_error /
// std::out_of_range for the second.
class JsonReader
{
public:
	explicit JsonReader(const std::string& text) : _text(text) {}

	NppJsonValue parseDocument()
	{
		skipSpace();
		NppJsonValue value = parseValue();
		skipSpace();
		if (_pos != _text.size())
			fail("unexpected trailing characters");
		return value;
	}

private:
	[[noreturn]] void fail(const char* what) const
	{
		throw std::runtime_error(std::string("[json.parse] ") + what);
	}

	bool atEnd() const { return _pos >= _text.size(); }
	char peek() const { return _text[_pos]; }
	char take() { return _text[_pos++]; }

	// The four whitespace characters RFC 8259 allows (nlohmann's
	// skip_whitespace: 0x20 0x09 0x0A 0x0D).
	void skipSpace()
	{
		while (!atEnd())
		{
			const char c = peek();
			if (c != ' ' && c != '\t' && c != '\n' && c != '\r')
				break;
			++_pos;
		}
	}

	NppJsonValue parseValue()
	{
		if (atEnd())
			fail("unexpected end of input");

		switch (peek())
		{
			case '{': return parseObject();
			case '[': return parseArray();
			case '"': return NppJsonValue(parseString());
			case 't': return parseWord("true", NppJsonValue::boolean(true));
			case 'f': return parseWord("false", NppJsonValue::boolean(false));
			case 'n': return parseWord("null", NppJsonValue::nullValue());
			default:  return parseNumber();
		}
	}

	NppJsonValue parseWord(const char* word, const NppJsonValue& value)
	{
		const size_t len = std::char_traits<char>::length(word);
		if (_text.compare(_pos, len, word) != 0)
			fail("invalid literal");
		_pos += len;
		return value;
	}

	// A number is kept as the literal text it was spelled with, so no double
	// round-trip can change what the document said (see the header).
	NppJsonValue parseNumber()
	{
		const size_t start = _pos;
		if (!atEnd() && (peek() == '-' || peek() == '+'))
			++_pos;
		while (!atEnd())
		{
			const char c = peek();
			const bool isDigit = c >= '0' && c <= '9';
			if (!isDigit && c != '.' && c != 'e' && c != 'E' && c != '-' && c != '+')
				break;
			++_pos;
		}
		if (_pos == start)
			fail("invalid value");
		return NppJsonValue::number(_text.substr(start, _pos - start));
	}

	// parser_host::get_string — the escapes the writer's dumpEscaped produces,
	// plus \uXXXX (surrogate pairs joined, then UTF-8 encoded, like nlohmann's
	// dump_escaped's inverse).
	std::string parseString()
	{
		if (take() != '"')
			fail("expected a string");

		std::string out;
		while (true)
		{
			if (atEnd())
				fail("unterminated string");
			const char c = take();
			if (c == '"')
				break;
			if (c != '\\')
			{
				out += c;
				continue;
			}
			if (atEnd())
				fail("unterminated escape");
			const char e = take();
			switch (e)
			{
				case '"':  out += '"';  break;
				case '\\': out += '\\'; break;
				case '/':  out += '/';  break;
				case 'b':  out += '\b'; break;
				case 'f':  out += '\f'; break;
				case 'n':  out += '\n'; break;
				case 'r':  out += '\r'; break;
				case 't':  out += '\t'; break;
				case 'u':  appendEscapedUnicode(out); break;
				default:   fail("invalid escape character");
			}
		}
		return out;
	}

	void appendEscapedUnicode(std::string& out)
	{
		unsigned long code = readHex4();
		// A low surrogate must follow a high one; the pair becomes one scalar.
		if (code >= 0xD800 && code <= 0xDBFF)
		{
			if (_text.compare(_pos, 2, "\\u") != 0)
				fail("missing low surrogate");
			_pos += 2;
			const unsigned long low = readHex4();
			if (low < 0xDC00 || low > 0xDFFF)
				fail("invalid low surrogate");
			code = 0x10000 + ((code - 0xD800) << 10) + (low - 0xDC00);
		}

		// utf8::utf8cp — one byte up to 0x7F, then the 11/16/21-bit forms.
		if (code < 0x80)
		{
			out += static_cast<char>(code);
		}
		else if (code < 0x800)
		{
			out += static_cast<char>(0xC0 | (code >> 6));
			out += static_cast<char>(0x80 | (code & 0x3F));
		}
		else if (code < 0x10000)
		{
			out += static_cast<char>(0xE0 | (code >> 12));
			out += static_cast<char>(0x80 | ((code >> 6) & 0x3F));
			out += static_cast<char>(0x80 | (code & 0x3F));
		}
		else
		{
			out += static_cast<char>(0xF0 | (code >> 18));
			out += static_cast<char>(0x80 | ((code >> 12) & 0x3F));
			out += static_cast<char>(0x80 | ((code >> 6) & 0x3F));
			out += static_cast<char>(0x80 | (code & 0x3F));
		}
	}

	unsigned long readHex4()
	{
		if (_pos + 4 > _text.size())
			fail("truncated \\u escape");

		unsigned long code = 0;
		for (size_t i = 0; i < 4; ++i)
		{
			const char c = _text[_pos + i];
			unsigned long digit = 0;
			if (c >= '0' && c <= '9')
				digit = static_cast<unsigned long>(c - '0');
			else if (c >= 'a' && c <= 'f')
				digit = static_cast<unsigned long>(c - 'a') + 10;
			else if (c >= 'A' && c <= 'F')
				digit = static_cast<unsigned long>(c - 'A') + 10;
			else
				fail("invalid \\u escape");
			code = (code << 4) | digit;
		}
		_pos += 4;
		return code;
	}

	NppJsonValue parseArray()
	{
		take();	// '['
		NppJsonValue value = NppJsonValue::array();
		skipSpace();
		if (!atEnd() && peek() == ']')
		{
			++_pos;
			return value;
		}

		while (true)
		{
			skipSpace();
			value.push_back(parseValue());
			skipSpace();
			if (atEnd())
				fail("unterminated array");
			const char c = take();
			if (c == ']')
				break;
			if (c != ',')
				fail("expected ',' or ']' in array");
		}
		return value;
	}

	NppJsonValue parseObject()
	{
		take();	// '{'
		NppJsonValue value = NppJsonValue::object();
		skipSpace();
		if (!atEnd() && peek() == '}')
		{
			++_pos;
			return value;
		}

		std::map<std::string, NppJsonValue>& members = value.objectRef();
		while (true)
		{
			skipSpace();
			if (atEnd() || peek() != '"')
				fail("expected an object key");
			const std::string key = parseString();
			skipSpace();
			if (atEnd() || take() != ':')
				fail("expected ':' after an object key");
			skipSpace();
			// A duplicate key keeps the last value (json's std::map insert or
			// assign), and objectRef() hands the members out in key order after
			// the parse, exactly like nlohmann's object does.
			members[key] = parseValue();

			skipSpace();
			if (atEnd())
				fail("unterminated object");
			const char c = take();
			if (c == '}')
				break;
			if (c != ',')
				fail("expected ',' or '}' in object");
		}
		return value;
	}

	const std::string& _text;
	size_t _pos = 0;
};

} // anonymous namespace

NppJsonValue nppJsonParse(const std::string& text)
{
	// nlohmann's parser skips a UTF-8 byte order mark before the document.
	size_t offset = 0;
	if (text.size() >= 3 && static_cast<unsigned char>(text[0]) == 0xEF &&
	    static_cast<unsigned char>(text[1]) == 0xBB &&
	    static_cast<unsigned char>(text[2]) == 0xBF)
		offset = 3;
	return JsonReader(text.substr(offset)).parseDocument();
}
