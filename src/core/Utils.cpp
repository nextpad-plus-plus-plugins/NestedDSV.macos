#include "Common.hpp"

#include <regex>

int Utils::StringtoInt(const string& str, int base) {
   if (str.empty()) return 0;

   try {
      return std::stoi(str, nullptr, base);
   }
   catch (...) {
      return 0;
   }
}

int Utils::StringtoInt(const wstring& str, int base) {
   if (str.empty()) return 0;

   try {
      return std::stoi(str, nullptr, base);
   }
   catch (...) {
      return 0;
   }
}

// UTF-8 <-> UTF-32 (wchar_t is 32-bit on macOS). Upstream uses
// std::wstring_convert<codecvt_utf8>, which throws on malformed input; here a
// malformed byte decodes to U+FFFD instead.
wstring Utils::NarrowToWide(const string& str) {
   wstring out;
   out.reserve(str.size());

   const auto* s{ reinterpret_cast<const unsigned char*>(str.data()) };
   const size_t n{ str.size() };
   size_t i{};

   while (i < n) {
      unsigned char c{ s[i] };
      uint32_t cp{};
      size_t len{};

      if (c < 0x80) { cp = c; len = 1; }
      else if ((c & 0xE0) == 0xC0) { cp = c & 0x1F; len = 2; }
      else if ((c & 0xF0) == 0xE0) { cp = c & 0x0F; len = 3; }
      else if ((c & 0xF8) == 0xF0) { cp = c & 0x07; len = 4; }
      else { out.push_back(0xFFFD); ++i; continue; }

      if (i + len > n) { out.push_back(0xFFFD); ++i; continue; }

      bool ok{ true };
      for (size_t k{ 1 }; k < len; ++k) {
         if ((s[i + k] & 0xC0) != 0x80) { ok = false; break; }
         cp = (cp << 6) | (s[i + k] & 0x3F);
      }

      if (!ok || (len == 2 && cp < 0x80) || (len == 3 && cp < 0x800) || (len == 4 && (cp < 0x10000 || cp > 0x10FFFF)) ||
          (cp >= 0xD800 && cp <= 0xDFFF)) {
         out.push_back(0xFFFD);
         ++i;
         continue;
      }

      out.push_back(static_cast<wchar_t>(cp));
      i += len;
   }

   return out;
}

string Utils::WideToNarrow(const wstring& wStr) {
   string out;
   out.reserve(wStr.size());

   for (wchar_t wc : wStr) {
      uint32_t cp{ static_cast<uint32_t>(wc) };
      if (cp > 0x10FFFF || (cp >= 0xD800 && cp <= 0xDFFF)) cp = 0xFFFD;

      if (cp < 0x80) {
         out.push_back(static_cast<char>(cp));
      }
      else if (cp < 0x800) {
         out.push_back(static_cast<char>(0xC0 | (cp >> 6)));
         out.push_back(static_cast<char>(0x80 | (cp & 0x3F)));
      }
      else if (cp < 0x10000) {
         out.push_back(static_cast<char>(0xE0 | (cp >> 12)));
         out.push_back(static_cast<char>(0x80 | ((cp >> 6) & 0x3F)));
         out.push_back(static_cast<char>(0x80 | (cp & 0x3F)));
      }
      else {
         out.push_back(static_cast<char>(0xF0 | (cp >> 18)));
         out.push_back(static_cast<char>(0x80 | ((cp >> 12) & 0x3F)));
         out.push_back(static_cast<char>(0x80 | ((cp >> 6) & 0x3F)));
         out.push_back(static_cast<char>(0x80 | (cp & 0x3F)));
      }
   }

   return out;
}

// Upstream upper-cases the generated File Type code with the C locale's
// towupper, which only folds ASCII letters (the code is ASCII by then).
wstring Utils::ToUpper(const wstring& str) {
   wstring out{ str };
   for (wchar_t& c : out)
      if (c >= L'a' && c <= L'z') c = static_cast<wchar_t>(c - L'a' + L'A');
   return out;
}

bool Utils::isInvalidRegex(const string& expr) {
   try {
      std::regex re(expr);
   }
   catch (const std::regex_error&) {
      return true;
   }

   return false;
}

string Utils::regexError(const wstring& expr) {
   try {
      std::wregex re(expr);
   }
   catch (const std::regex_error& e) {
      return e.what();
   }

   return "";
}
