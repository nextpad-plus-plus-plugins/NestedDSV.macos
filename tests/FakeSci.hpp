// FakeSci - an in-memory Scintilla document answering the messages the
// engine sends, with Scintilla 5 semantics (UTF-8 character stepping for
// SCI_POSITIONRELATIVE / SCI_COUNTCHARACTERS, CR and LF as separate
// characters, style bytes per position, fold levels + expansion per line).
#pragma once

#include "ConfigIO.hpp"

#include <map>

class FakeSci {
public:
   explicit FakeSci(const string& text = "") { setText(text); }

   void setText(const string& text);
   const string& text() const { return doc; }

   Sci sci() { return Sci{ &FakeSci::direct, reinterpret_cast<sptr_t>(this) }; }

   // Viewport for SCI_GETFIRSTVISIBLELINE / SCI_LINESONSCREEN.
   intptr_t firstVisible{ 0 };
   intptr_t linesOnScreen{ 40 };
   intptr_t caret{ 0 };

   vector<unsigned char> styles;     // one per byte
   vector<int> foldLevels;           // one per line
   vector<bool> foldExpanded;        // one per line
   std::map<int, StyleInfo> styleDefs;
   string clipboard;                 // SCI_COPYRANGE
   int undoDepth{};

   intptr_t lineStart(intptr_t line) const;
   intptr_t lineEnd(intptr_t line) const;   // before the line ending
   intptr_t lineCount() const { return static_cast<intptr_t>(starts.size()); }
   intptr_t lineFromPos(intptr_t pos) const;
   intptr_t nextPos(intptr_t pos) const;     // Document::NextPosition(pos, +1)
   intptr_t prevPos(intptr_t pos) const;

   // Style of every byte in [from, to)
   bool allStyled(intptr_t from, intptr_t to, int style) const;

private:
   static sptr_t direct(sptr_t ptr, unsigned int msg, uptr_t wParam, sptr_t lParam);
   intptr_t handle(unsigned int msg, uintptr_t wParam, intptr_t lParam);
   void reindex();

   string doc;
   vector<intptr_t> starts;  // line start positions
   intptr_t styleStart{};
};
