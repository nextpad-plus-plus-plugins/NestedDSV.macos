// Ini - the Win32 private-profile API that upstream ConfigIO is built on
// (GetPrivateProfileStringA / WritePrivateProfileStringA), reimplemented on
// plain files with the Windows semantics upstream relies on:
//  * section and key names match case-insensitively; the first match wins
//  * key names and values are trimmed; a value wrapped in matching quotes
//    loses the quotes
//  * writing a key replaces its value in place (the rest of the file is kept
//    byte for byte), adds it at the end of its section, or appends a new
//    section; a null value deletes the key, a null key deletes the section
//  * new lines follow the file's own line endings (CRLF for new files)
// Files are UTF-8; values are returned as raw bytes like the "A" API.
// Parsed files are cached and re-read when their size or mtime changes.
#pragma once

#include <string>
#include <vector>

namespace ini {

// GetPrivateProfileStringA(section, key, def, ..., file)
std::string get(const std::string& file, const std::string& section, const std::string& key,
                const std::string& def = "");

// GetPrivateProfileStringA(NULL, ...): every section name, in file order.
std::vector<std::string> sections(const std::string& file);

// GetPrivateProfileStringA(section, NULL, ...): every key of the section.
std::vector<std::string> keys(const std::string& file, const std::string& section);

// WritePrivateProfileStringA(section, key, value, file). Returns false when the
// file cannot be written.
bool set(const std::string& file, const std::string& section, const std::string& key, const std::string& value);
bool deleteKey(const std::string& file, const std::string& section, const std::string& key);
bool deleteSection(const std::string& file, const std::string& section);

// WritePrivateProfileString(NULL, NULL, NULL, NULL): drop every cached file.
void flush();

}  // namespace ini
