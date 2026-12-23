#ifndef RUNNER_WINDOW_PLACEMENT_H_
#define RUNNER_WINDOW_PLACEMENT_H_

// Pure window placement rules (UX-3), free of Win32 calls so they are unit
// tested on synthetic monitor layouts (windows/runner/test/).
//
// - The restored window always lies inside the visible work area of one
//   monitor: the one it overlaps most, else the one nearest to it, else the
//   primary (index 0). A removed monitor therefore never leaves the window
//   off-screen.
// - It is never larger than that work area; the minimum size gives way to a
//   smaller work area (1366x768 at 150% is only about 911x512 logical).
// - Small work areas start maximized.

#include <algorithm>
#include <cstdint>
#include <vector>

namespace placement {

struct Box {
  int64_t left = 0;
  int64_t top = 0;
  int64_t right = 0;
  int64_t bottom = 0;
  int64_t width() const { return right - left; }
  int64_t height() const { return bottom - top; }
  bool empty() const { return width() <= 0 || height() <= 0; }
};

inline int64_t OverlapArea(const Box& a, const Box& b) {
  const int64_t w = (std::min)(a.right, b.right) - (std::max)(a.left, b.left);
  const int64_t h = (std::min)(a.bottom, b.bottom) - (std::max)(a.top, b.top);
  return (w > 0 && h > 0) ? w * h : 0;
}

inline int64_t DistanceSquared(const Box& a, const Box& b) {
  // Gap between the boxes on each axis (0 when they overlap on that axis).
  const int64_t dx = (std::max<int64_t>)(
      {0, b.left - a.right, a.left - b.right});
  const int64_t dy = (std::max<int64_t>)(
      {0, b.top - a.bottom, a.top - b.bottom});
  return dx * dx + dy * dy;
}

// Index of the work area to place [window] on. [works] lists the work areas
// of the connected monitors, primary first. Returns -1 when there are none.
inline int PickWorkArea(const Box& window, const std::vector<Box>& works) {
  if (works.empty()) return -1;
  int best = -1;
  int64_t best_area = 0;
  for (size_t i = 0; i < works.size(); ++i) {
    const int64_t a = OverlapArea(window, works[i]);
    if (a > best_area) {
      best_area = a;
      best = static_cast<int>(i);
    }
  }
  if (best >= 0) return best;
  int64_t best_d = -1;
  for (size_t i = 0; i < works.size(); ++i) {
    const int64_t d = DistanceSquared(window, works[i]);
    if (best_d < 0 || d < best_d) {
      best_d = d;
      best = static_cast<int>(i);
    }
  }
  return best < 0 ? 0 : best;
}

// [window] moved and shrunk to fit entirely inside [work]. [min_w] and
// [min_h] are the minimum size, applied only where the work area allows.
inline Box ClampToWorkArea(const Box& window, const Box& work, int64_t min_w,
                           int64_t min_h) {
  if (work.empty()) return window;
  int64_t w = (std::max)(window.width(), (std::min)(min_w, work.width()));
  int64_t h = (std::max)(window.height(), (std::min)(min_h, work.height()));
  w = (std::min)(w, work.width());
  h = (std::min)(h, work.height());
  int64_t x = std::clamp(window.left, work.left, work.right - w);
  int64_t y = std::clamp(window.top, work.top, work.bottom - h);
  return Box{x, y, x + w, y + h};
}

// The window placed on the best monitor and clamped to its work area.
inline Box Place(const Box& window, const std::vector<Box>& works,
                 int64_t min_w, int64_t min_h) {
  const int i = PickWorkArea(window, works);
  if (i < 0) return window;
  const Box& work = works[static_cast<size_t>(i)];
  // A window entirely on a removed or far monitor keeps its size but moves
  // to the chosen work area's corner before clamping.
  Box start = window;
  if (OverlapArea(window, work) == 0) {
    start = Box{work.left, work.top, work.left + window.width(),
                work.top + window.height()};
  }
  return ClampToWorkArea(start, work, min_w, min_h);
}

// Logical size (96 dpi units) below which the app starts maximized.
constexpr int64_t kSmallWorkWidth = 1280;
constexpr int64_t kSmallWorkHeight = 760;

inline bool StartMaximized(const Box& work, double scale) {
  if (scale <= 0) scale = 1;
  return work.width() < static_cast<int64_t>(kSmallWorkWidth * scale) ||
         work.height() < static_cast<int64_t>(kSmallWorkHeight * scale);
}

// Minimum window size in logical px (UX-3: 900x560 stays fully usable).
constexpr int64_t kMinWidth = 900;
constexpr int64_t kMinHeight = 560;

}  // namespace placement

#endif  // RUNNER_WINDOW_PLACEMENT_H_
