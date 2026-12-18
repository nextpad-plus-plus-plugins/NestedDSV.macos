#include "FakeSci.hpp"

#include <algorithm>
#include <cstring>

void FakeSci::setText(const string& text) {
   doc = text;
   styles.assign(doc.size(), 0);
   reindex();
   foldLevels.assign(starts.size(), SC_FOLDLEVELBASE);
   foldExpanded.assign(starts.size(), true);
}

void FakeSci::reindex() {
   starts.clear();
   starts.push_back(0);
   for (size_t i{}; i < doc.size(); ++i) {
      if (doc[i] == '\r') {
         if (i + 1 < doc.size() && doc[i + 1] == '\n') ++i;
         starts.push_back(static_cast<intptr_t>(i + 1));
      }
      else if (doc[i] == '\n') {
         starts.push_back(static_cast<intptr_t>(i + 1));
      }
   }
   foldLevels.resize(starts.size(), SC_FOLDLEVELBASE);
   foldExpanded.resize(starts.size(), true);
}

intptr_t FakeSci::lineStart(intptr_t line) const {
   if (line < 0) return 0;
   if (line >= lineCount()) return static_cast<intptr_t>(doc.size());
   return starts[line];
}

intptr_t FakeSci::lineEnd(intptr_t line) const {
   if (line < 0) return 0;
   if (line >= lineCount()) return static_cast<intptr_t>(doc.size());
   intptr_t end{ (line + 1 < lineCount()) ? starts[line + 1] : static_cast<intptr_t>(doc.size()) };
   while (end > starts[line] && (doc[end - 1] == '\n' || doc[end - 1] == '\r')) --end;
   return end;
}

intptr_t FakeSci::lineFromPos(intptr_t pos) const {
   if (pos <= 0) return 0;
   auto it{ std::upper_bound(starts.begin(), starts.end(), pos) };
   return static_cast<intptr_t>(it - starts.begin()) - 1;
}

static bool isTrail(unsigned char c) { return (c & 0xC0) == 0x80; }

intptr_t FakeSci::nextPos(intptr_t pos) const {
   const intptr_t len{ static_cast<intptr_t>(doc.size()) };
   if (pos + 1 <= 0) return 0;
   if (pos + 1 >= len) return len;

   unsigned char lead{ static_cast<unsigned char>(doc[pos]) };
   intptr_t width{ 1 };
   if (lead >= 0xF0) width = 4;
   else if (lead >= 0xE0) width = 3;
   else if (lead >= 0xC0) width = 2;

   intptr_t next{ pos + 1 };
   for (intptr_t k{ 1 }; k < width && next < len && isTrail(static_cast<unsigned char>(doc[next])); ++k) ++next;
   return next;
}

intptr_t FakeSci::prevPos(intptr_t pos) const {
   if (pos <= 0) return 0;
   intptr_t p{ pos - 1 };
   while (p > 0 && isTrail(static_cast<unsigned char>(doc[p]))) --p;
   return p;
}

bool FakeSci::allStyled(intptr_t from, intptr_t to, int style) const {
   for (intptr_t i{ from }; i < to; ++i)
      if (styles[i] != style) return false;
   return true;
}

sptr_t FakeSci::direct(sptr_t ptr, unsigned int msg, uptr_t wParam, sptr_t lParam) {
   return static_cast<sptr_t>(reinterpret_cast<FakeSci*>(ptr)->handle(msg, wParam, lParam));
}

intptr_t FakeSci::handle(unsigned int msg, uintptr_t wParam, intptr_t lParam) {
   const intptr_t len{ static_cast<intptr_t>(doc.size()) };
   const auto w{ static_cast<intptr_t>(wParam) };

   switch (msg) {
   case SCI_GETLENGTH: return len;
   case SCI_GETLINECOUNT: return lineCount();
   case SCI_POSITIONFROMLINE: return (w < 0 || w > lineCount()) ? -1 : lineStart(w);
   case SCI_GETLINEENDPOSITION: return lineEnd(w);
   case SCI_LINEFROMPOSITION: return lineFromPos(w);
   case SCI_LINELENGTH: {
      if (w < 0 || w >= lineCount()) return 0;
      intptr_t end{ (w + 1 < lineCount()) ? starts[w + 1] : len };
      return end - starts[w];
   }
   case SCI_GETLINE: {
      if (w < 0 || w >= lineCount()) return 0;
      intptr_t end{ (w + 1 < lineCount()) ? starts[w + 1] : len };
      if (lParam) memcpy(reinterpret_cast<char*>(lParam), doc.data() + starts[w], end - starts[w]);
      return end - starts[w];
   }
   case SCI_GETCHARAT: return (w < 0 || w >= len) ? 0 : static_cast<intptr_t>(doc[w]);
   case SCI_GETCURRENTPOS: return caret;
   case SCI_GOTOPOS: caret = std::clamp<intptr_t>(w, 0, len); return 0;
   case SCI_SETXCARETPOLICY: return 0;

   case SCI_POSITIONRELATIVE: {
      intptr_t pos{ w };
      intptr_t n{ lParam };
      if (pos < 0 || pos > len) return 0;
      while (n > 0) {
         intptr_t nx{ nextPos(pos) };
         if (nx == pos) return 0;
         pos = nx;
         --n;
      }
      while (n < 0) {
         intptr_t pv{ prevPos(pos) };
         if (pv == pos) return 0;
         pos = pv;
         ++n;
      }
      return pos;
   }
   case SCI_COUNTCHARACTERS: {
      intptr_t count{}, i{ w };
      while (i < lParam) {
         ++count;
         intptr_t nx{ nextPos(i) };
         if (nx == i) break;
         i = nx;
      }
      return count;
   }
   case SCI_GETTEXTRANGEFULL: {
      auto* tr{ reinterpret_cast<Sci_TextRangeFull*>(lParam) };
      intptr_t a{ std::clamp<intptr_t>(tr->chrg.cpMin, 0, len) };
      intptr_t b{ (tr->chrg.cpMax < 0) ? len : std::clamp<intptr_t>(tr->chrg.cpMax, 0, len) };
      if (b < a) b = a;
      memcpy(tr->lpstrText, doc.data() + a, b - a);
      tr->lpstrText[b - a] = '\0';
      return b - a;
   }

   case SCI_STARTSTYLING: styleStart = w; return 0;
   case SCI_SETSTYLING: {
      for (intptr_t i{}; i < w && styleStart + i < len; ++i)
         if (styleStart + i >= 0) styles[styleStart + i] = static_cast<unsigned char>(lParam);
      styleStart += w;
      return 0;
   }
   case SCI_GETSTYLEAT: return (w < 0 || w >= len) ? 0 : styles[w];

   case SCI_STYLESETBACK: styleDefs[static_cast<int>(w)].backColor = static_cast<int>(lParam); return 0;
   case SCI_STYLESETFORE: styleDefs[static_cast<int>(w)].foreColor = static_cast<int>(lParam); return 0;
   case SCI_STYLESETBOLD: styleDefs[static_cast<int>(w)].bold = static_cast<int>(lParam); return 0;
   case SCI_STYLESETITALIC: styleDefs[static_cast<int>(w)].italics = static_cast<int>(lParam); return 0;
   case SCI_STYLEGETBACK: return styleDefs[static_cast<int>(w)].backColor;
   case SCI_STYLEGETFORE: return styleDefs[static_cast<int>(w)].foreColor;
   case SCI_STYLEGETBOLD: return styleDefs[static_cast<int>(w)].bold;
   case SCI_STYLEGETITALIC: return styleDefs[static_cast<int>(w)].italics;
   case SCI_STYLESETFONT:
   case SCI_STYLESETWEIGHT:
   case SCI_CALLTIPUSESTYLE:
      return 0;

   case SCI_SETFOLDLEVEL: if (w >= 0 && w < lineCount()) foldLevels[w] = static_cast<int>(lParam); return 0;
   case SCI_GETFOLDLEVEL: return (w >= 0 && w < lineCount()) ? foldLevels[w] : SC_FOLDLEVELBASE;
   case SCI_GETFOLDEXPANDED: return (w >= 0 && w < lineCount()) ? foldExpanded[w] : 1;
   case SCI_TOGGLEFOLD: if (w >= 0 && w < lineCount()) foldExpanded[w] = !foldExpanded[w]; return 0;
   case SCI_GETFOLDPARENT: {
      if (w < 0 || w >= lineCount()) return -1;
      int level{ foldLevels[w] & SC_FOLDLEVELNUMBERMASK };
      for (intptr_t l{ w - 1 }; l >= 0; --l) {
         if ((foldLevels[l] & SC_FOLDLEVELHEADERFLAG) && (foldLevels[l] & SC_FOLDLEVELNUMBERMASK) < level) return l;
      }
      return -1;
   }

   case SCI_GETFIRSTVISIBLELINE: return firstVisible;
   case SCI_LINESONSCREEN: return linesOnScreen;
   case SCI_DOCLINEFROMVISIBLE: return w;

   case SCI_COPYRANGE: {
      intptr_t a{ std::clamp<intptr_t>(w, 0, len) }, b{ std::clamp<intptr_t>(lParam, 0, len) };
      clipboard = doc.substr(a, b > a ? b - a : 0);
      return 0;
   }
   case SCI_DELETERANGE: {
      intptr_t a{ std::clamp<intptr_t>(w, 0, len) }, n{ std::clamp<intptr_t>(lParam, 0, len - a) };
      doc.erase(a, n);
      styles.erase(styles.begin() + a, styles.begin() + a + n);
      reindex();
      return 0;
   }
   case SCI_INSERTTEXT: {
      const char* t{ reinterpret_cast<const char*>(lParam) };
      intptr_t at{ (w < 0) ? caret : std::clamp<intptr_t>(w, 0, len) };
      size_t n{ strlen(t) };
      doc.insert(at, t, n);
      styles.insert(styles.begin() + at, n, 0);
      reindex();
      return 0;
   }
   case SCI_BEGINUNDOACTION: ++undoDepth; return 0;
   case SCI_ENDUNDOACTION: --undoDepth; return 0;

   default:
      return 0;
   }
}
