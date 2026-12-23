// Unit tests for window_placement.h on synthetic monitor layouts.
// Built and run by CI (cl /std:c++17); exits non-zero on the first failure.
#include <cstdio>
#include <cstdlib>
#include <vector>

#include "../window_placement.h"

using placement::Box;

static int failures = 0;

static void Check(bool ok, const char* what, int line) {
  if (!ok) {
    std::printf("FAIL line %d: %s\n", line, what);
    ++failures;
  }
}
#define CHECK(x) Check((x), #x, __LINE__)

static bool Inside(const Box& in, const Box& out) {
  return in.left >= out.left && in.top >= out.top && in.right <= out.right &&
         in.bottom <= out.bottom;
}

static bool Same(const Box& a, const Box& b) {
  return a.left == b.left && a.top == b.top && a.right == b.right &&
         a.bottom == b.bottom;
}

int main() {
  // 1366x768 laptop with a 40 px taskbar at the bottom.
  const Box laptop{0, 0, 1366, 728};
  // A 1920x1080 monitor to the right of it.
  const Box right{1366, 0, 3286, 1040};
  // A monitor to the left, with negative coordinates.
  const Box left{-1920, 0, 0, 1040};

  // Saved window larger than the laptop: shrunk and kept inside.
  {
    const Box saved{100, 100, 100 + 1600, 100 + 1000};
    const Box r = placement::Place(saved, {laptop}, 900, 560);
    CHECK(Inside(r, laptop));
    CHECK(r.width() == 1366 && r.height() == 728);
  }
  // Partly off the bottom-right edge: moved back, size kept.
  {
    const Box saved{1000, 500, 1000 + 900, 500 + 600};
    const Box r = placement::Place(saved, {laptop}, 900, 560);
    CHECK(Inside(r, laptop));
    CHECK(r.width() == 900 && r.height() == 600);
  }
  // Saved on the second monitor which is now removed: lands on the laptop.
  {
    const Box saved{1500, 100, 1500 + 1200, 100 + 800};
    const Box r = placement::Place(saved, {laptop}, 900, 560);
    CHECK(Inside(r, laptop));
    CHECK(r.width() == 1200 && r.height() == 728);
  }
  // Two monitors: a window mostly on the right one stays there.
  {
    const Box saved{1300, 50, 1300 + 1200, 50 + 800};
    const Box r = placement::Place(saved, {laptop, right}, 900, 560);
    CHECK(Inside(r, right));
    CHECK(r.width() == 1200 && r.height() == 800);
  }
  // Window on a monitor at negative coordinates keeps its place.
  {
    const Box saved{-1800, 100, -1800 + 1000, 100 + 700};
    const Box r = placement::Place(saved, {laptop, right, left}, 900, 560);
    CHECK(Same(r, saved));
  }
  // Far away (no overlap with any monitor): nearest work area.
  {
    const Box saved{5000, 3000, 5000 + 1000, 3000 + 700};
    const Box r = placement::Place(saved, {laptop, right}, 900, 560);
    CHECK(Inside(r, right));
  }
  // Minimum size grows a tiny saved window, but never past the work area.
  {
    const Box saved{10, 10, 10 + 300, 10 + 200};
    const Box r = placement::Place(saved, {laptop}, 900, 560);
    CHECK(r.width() == 900 && r.height() == 560);
    const Box small{0, 0, 800, 500};
    const Box r2 = placement::Place(saved, {small}, 900, 560);
    CHECK(Inside(r2, small));
    CHECK(r2.width() == 800 && r2.height() == 500);
  }
  // DPI change: a suggested rectangle bigger than the new monitor's work
  // area (moved to a 150% laptop) is clamped.
  {
    const Box suggested{200, 100, 200 + 1920, 100 + 1200};
    const Box r = placement::ClampToWorkArea(suggested, laptop, 1350, 840);
    CHECK(Inside(r, laptop));
  }
  // No monitors: unchanged.
  {
    const Box saved{1, 2, 3, 4};
    CHECK(Same(placement::Place(saved, {}, 900, 560), saved));
  }
  // Start maximized on small work areas (logical size below 1280x760).
  CHECK(placement::StartMaximized(laptop, 1.0));          // 1366x728
  CHECK(placement::StartMaximized(Box{0, 0, 1366, 728}, 1.5));
  CHECK(!placement::StartMaximized(Box{0, 0, 1920, 1040}, 1.0));
  CHECK(placement::StartMaximized(Box{0, 0, 1920, 1040}, 1.5));  // 1280x693
  CHECK(!placement::StartMaximized(Box{0, 0, 2560, 1400}, 1.5));

  if (failures) {
    std::printf("%d failure(s)\n", failures);
    return EXIT_FAILURE;
  }
  std::printf("window placement: all checks passed\n");
  return EXIT_SUCCESS;
}
