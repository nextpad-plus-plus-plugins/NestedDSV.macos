// Common - shared declarations for the portable core (no AppKit, no host).
#pragma once

#include <cstdint>
#include <string>
#include <string_view>
#include <vector>

#include "Scintilla.h"

using std::string;
using std::string_view;
using std::to_string;
using std::to_wstring;
using std::vector;
using std::wstring;

constexpr int FW_LINE_MAX_LENGTH{ 32767 };
constexpr int ADFT_MAX{ 3 };
constexpr int MAXBYTE_LEVEL{ 0xFF };  // Win32 MAXBYTE: "all fold levels"

// A Scintilla editor addressed through its direct function (the same
// mechanism upstream uses via SCI_GETDIRECTFUNCTION/SCI_GETDIRECTPOINTER).
// Valid for the duration of one synchronous operation.
struct Sci {
   SciFnDirect fn{};
   sptr_t ptr{};

   intptr_t operator()(unsigned int msg, uintptr_t wParam = 0, intptr_t lParam = 0) const {
      return fn ? static_cast<intptr_t>(fn(ptr, msg, wParam, lParam)) : 0;
   }
   explicit operator bool() const { return fn != nullptr; }
};

namespace Utils {
   int StringtoInt(const string& str, int base = 10);
   int StringtoInt(const wstring& str, int base = 10);
   wstring NarrowToWide(const string& str);
   string WideToNarrow(const wstring& wStr);
   wstring ToUpper(const wstring& str);
   bool isInvalidRegex(const string& expr);
   // Returns the std::regex error text, or "" when the expression is valid.
   string regexError(const wstring& expr);
}
