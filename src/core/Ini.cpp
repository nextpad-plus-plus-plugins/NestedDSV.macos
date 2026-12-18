#include "Ini.hpp"

#include <sys/stat.h>

#include <fstream>
#include <map>
#include <sstream>

namespace ini {
namespace {

struct Line {
   std::string text;  // without the line ending
   std::string eol;   // "\r\n", "\n", "\r" or "" (last line)
};

struct Section {
   std::string name;     // trimmed, as written
   size_t header{};      // index of the "[name]" line
   size_t end{};         // one past its last line (next header or EOF)
};

struct Parsed {
   std::vector<Line> lines;
   std::vector<Section> sections;
   std::string eol{ "\r\n" };  // line ending used for new lines
};

struct Cached {
   long long size{ -1 };
   long long mtime{ -1 };
   Parsed parsed;
};

std::map<std::string, Cached>& cache() {
   static std::map<std::string, Cached> c;
   return c;
}

bool isBlank(char c) { return c == ' ' || c == '\t'; }

std::string trim(const std::string& s) {
   size_t b{}, e{ s.size() };
   while (b < e && isBlank(s[b])) ++b;
   while (e > b && isBlank(s[e - 1])) --e;
   return s.substr(b, e - b);
}

char lower(char c) { return (c >= 'A' && c <= 'Z') ? static_cast<char>(c - 'A' + 'a') : c; }

bool sameName(const std::string& a, const std::string& b) {
   if (a.size() != b.size()) return false;
   for (size_t i{}; i < a.size(); ++i)
      if (lower(a[i]) != lower(b[i])) return false;
   return true;
}

// Text of a line with a leading UTF-8 BOM (first line only) removed.
std::string body(const Parsed& p, size_t i) {
   const std::string& t{ p.lines[i].text };
   if (i == 0 && t.size() >= 3 && static_cast<unsigned char>(t[0]) == 0xEF &&
       static_cast<unsigned char>(t[1]) == 0xBB && static_cast<unsigned char>(t[2]) == 0xBF)
      return t.substr(3);
   return t;
}

bool headerName(const std::string& text, std::string& name) {
   std::string t{ trim(text) };
   if (t.empty() || t[0] != '[') return false;
   size_t close{ t.find(']') };
   name = trim(t.substr(1, (close == std::string::npos ? t.size() : close) - 1));
   return true;
}

void index(Parsed& p) {
   p.sections.clear();
   for (size_t i{}; i < p.lines.size(); ++i) {
      std::string name;
      if (headerName(body(p, i), name)) {
         if (!p.sections.empty()) p.sections.back().end = i;
         p.sections.push_back(Section{ name, i, p.lines.size() });
      }
   }
   if (!p.sections.empty()) p.sections.back().end = p.lines.size();
}

Parsed parse(const std::string& data) {
   Parsed p;
   bool eolSeen{};
   size_t i{};

   while (i < data.size()) {
      size_t j{ i };
      while (j < data.size() && data[j] != '\r' && data[j] != '\n') ++j;

      Line line{ data.substr(i, j - i), "" };
      if (j < data.size()) {
         if (data[j] == '\r' && j + 1 < data.size() && data[j + 1] == '\n') {
            line.eol = "\r\n";
            j += 2;
         }
         else {
            line.eol = std::string(1, data[j]);
            ++j;
         }
         if (!eolSeen) {
            p.eol = line.eol;
            eolSeen = true;
         }
      }
      p.lines.push_back(line);
      i = j;
   }

   index(p);
   return p;
}

bool statFile(const std::string& file, long long& size, long long& mtime) {
   struct stat st {};
   if (stat(file.c_str(), &st) != 0) return false;
   size = static_cast<long long>(st.st_size);
   mtime = static_cast<long long>(st.st_mtimespec.tv_sec) * 1000000000LL + st.st_mtimespec.tv_nsec;
   return true;
}

// The parsed file (empty when it does not exist), re-read when it changed.
const Parsed& load(const std::string& file) {
   Cached& c{ cache()[file] };
   long long size{ -1 }, mtime{ -1 };

   if (!statFile(file, size, mtime)) {
      c = Cached{};
      return c.parsed;
   }

   if (size != c.size || mtime != c.mtime) {
      std::ifstream in(file, std::ios::binary);
      std::stringstream ss;
      ss << in.rdbuf();
      c.parsed = parse(ss.str());
      c.size = size;
      c.mtime = mtime;
   }
   return c.parsed;
}

bool save(const std::string& file, const Parsed& p) {
   std::string out;
   for (const Line& l : p.lines) out += l.text + l.eol;

   {
      std::ofstream fs(file, std::ios::out | std::ios::binary | std::ios::trunc);
      if (!fs) return false;
      fs.write(out.data(), static_cast<std::streamsize>(out.size()));
      if (!fs) return false;
   }
   cache().erase(file);
   return true;
}

const Section* findSection(const Parsed& p, const std::string& section) {
   for (const Section& s : p.sections)
      if (sameName(s.name, section)) return &s;
   return nullptr;
}

// Line index of key within the section, or npos.
size_t findKey(const Parsed& p, const Section& s, const std::string& key) {
   for (size_t i{ s.header + 1 }; i < s.end; ++i) {
      const std::string& t{ p.lines[i].text };
      size_t eq{ t.find('=') };
      if (eq == std::string::npos) continue;
      if (sameName(trim(t.substr(0, eq)), key)) return i;
   }
   return std::string::npos;
}

std::string unquote(const std::string& v) {
   if (v.size() >= 2 && (v.front() == '"' || v.front() == '\'') && v.back() == v.front())
      return v.substr(1, v.size() - 2);
   return v;
}

// Ensure the last line carries a line ending before lines are appended.
void terminateLast(Parsed& p) {
   if (!p.lines.empty() && p.lines.back().eol.empty()) p.lines.back().eol = p.eol;
}

}  // namespace

std::string get(const std::string& file, const std::string& section, const std::string& key, const std::string& def) {
   const Parsed& p{ load(file) };
   const Section* s{ findSection(p, trim(section)) };
   if (!s) return trim(def);

   size_t at{ findKey(p, *s, trim(key)) };
   if (at == std::string::npos) return trim(def);

   const std::string& t{ p.lines[at].text };
   return unquote(trim(t.substr(t.find('=') + 1)));
}

std::vector<std::string> sections(const std::string& file) {
   std::vector<std::string> out;
   for (const Section& s : load(file).sections) out.push_back(s.name);
   return out;
}

std::vector<std::string> keys(const std::string& file, const std::string& section) {
   std::vector<std::string> out;
   const Parsed& p{ load(file) };
   const Section* s{ findSection(p, trim(section)) };
   if (!s) return out;

   for (size_t i{ s->header + 1 }; i < s->end; ++i) {
      const std::string& t{ p.lines[i].text };
      size_t eq{ t.find('=') };
      if (eq == std::string::npos) continue;
      std::string k{ trim(t.substr(0, eq)) };
      if (!k.empty()) out.push_back(k);
   }
   return out;
}

bool set(const std::string& file, const std::string& section, const std::string& key, const std::string& value) {
   Parsed p{ load(file) };
   const std::string sec{ trim(section) }, k{ trim(key) }, v{ trim(value) };
   const Section* s{ findSection(p, sec) };

   if (!s) {
      terminateLast(p);
      p.lines.push_back(Line{ "[" + sec + "]", p.eol });
      p.lines.push_back(Line{ k + "=" + v, p.eol });
      return save(file, p);
   }

   size_t at{ findKey(p, *s, k) };
   if (at != std::string::npos) {
      const std::string& t{ p.lines[at].text };
      p.lines[at].text = trim(t.substr(0, t.find('='))) + "=" + v;
      return save(file, p);
   }

   // New key: after the section's last non-blank line.
   size_t insertAt{ s->end };
   while (insertAt > s->header + 1 && trim(p.lines[insertAt - 1].text).empty()) --insertAt;
   if (insertAt == p.lines.size()) terminateLast(p);
   p.lines.insert(p.lines.begin() + static_cast<long>(insertAt), Line{ k + "=" + v, p.eol });
   return save(file, p);
}

bool deleteKey(const std::string& file, const std::string& section, const std::string& key) {
   Parsed p{ load(file) };
   const Section* s{ findSection(p, trim(section)) };
   if (!s) return true;

   size_t at{ findKey(p, *s, trim(key)) };
   if (at == std::string::npos) return true;

   p.lines.erase(p.lines.begin() + static_cast<long>(at));
   return save(file, p);
}

bool deleteSection(const std::string& file, const std::string& section) {
   Parsed p{ load(file) };
   const Section* s{ findSection(p, trim(section)) };
   if (!s) return true;

   p.lines.erase(p.lines.begin() + static_cast<long>(s->header), p.lines.begin() + static_cast<long>(s->end));
   return save(file, p);
}

void flush() { cache().clear(); }

}  // namespace ini
