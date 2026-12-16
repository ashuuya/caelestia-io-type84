// SPDX-License-Identifier: GPL-3.0-or-later

#include "MusicRenderer.h"

#include <algorithm>
#include <cmath>

namespace {

constexpr double Pi = M_PI;

LedColor hsv(double hueDeg, double saturation, double value)
{
    const double h = std::fmod(std::fmod(hueDeg, 360.0) + 360.0, 360.0) / 60.0;
    const double s = std::clamp(saturation, 0.0, 1.0);
    const double v = std::clamp(value, 0.0, 1.0);
    const double c = v * s;
    const double x = c * (1.0 - std::abs(std::fmod(h, 2.0) - 1.0));
    const double m = v - c;
    double r = 0;
    double g = 0;
    double b = 0;
    switch (static_cast<int>(h) % 6) {
    case 0: r = c; g = x; break;
    case 1: r = x; g = c; break;
    case 2: g = c; b = x; break;
    case 3: g = x; b = c; break;
    case 4: r = x; b = c; break;
    default: r = c; b = x; break;
    }
    return {
        static_cast<int>(std::lround((r + m) * 255.0)),
        static_cast<int>(std::lround((g + m) * 255.0)),
        static_cast<int>(std::lround((b + m) * 255.0))};
}

LedColor scale(LedColor color, double factor)
{
    const double f = std::clamp(factor, 0.0, 1.0);
    return {
        static_cast<int>(std::lround(color.r * f)),
        static_cast<int>(std::lround(color.g * f)),
        static_cast<int>(std::lround(color.b * f))};
}

LedColor solidBackground(int bgMode)
{
    switch (bgMode) {
    case 6: return {255, 0, 0};
    case 7: return {255, 165, 0};
    case 8: return {255, 255, 0};
    case 9: return {0, 255, 0};
    case 10: return {0, 255, 255};
    case 11: return {0, 0, 255};
    default: return {0, 0, 0};
    }
}

// Heart silhouette on the 6-row grid, coordinates from the prototype.
const QPoint Hearts[] = {
    {4, 0}, {5, 0}, {8, 0}, {9, 0},
    {3, 1}, {4, 1}, {5, 1}, {6, 1}, {7, 1}, {8, 1}, {9, 1}, {10, 1},
    {4, 2}, {5, 2}, {6, 2}, {7, 2}, {8, 2},
    {5, 3}, {6, 3}, {7, 3},
    {6, 4}, {7, 4},
};

} // namespace

namespace {

const double BandFrequencies[MusicBandCount] = {
    62.5, 125, 187.5, 250, 375, 500, 687.5, 937.5,
    1250, 1687.5, 2250, 3000, 4000, 5250, 6500, 7500,
};
const double BandGains[MusicBandCount] = {
    0.85, 0.95, 1.05, 1.15, 1.30, 1.45, 1.65, 1.85,
    2.10, 2.35, 2.65, 2.95, 3.30, 3.65, 4.00, 4.30,
};

} // namespace

MusicAnalysis analyzeMusicFrame(const QByteArray &window, int sensitivity)
{
    MusicAnalysis out;
    out.bands = QVector<double>(MusicBandCount, 0.0);
    constexpr int Frames = 512;
    if (window.size() < Frames * 4)
        return out;
    const auto *samples = reinterpret_cast<const qint16 *>(window.constData());
    QVector<double> mono(Frames);
    double energy = 0;
    for (int i = 0; i < Frames; ++i) {
        mono[i] = (samples[i * 2] + samples[i * 2 + 1]) / 2.0;
        energy += mono[i] * mono[i];
    }
    out.rawRms = std::sqrt(energy / Frames);
    if (out.rawRms < 38.0)
        return out;
    const double sensMul = 0.32 + (std::clamp(sensitivity, 1, 100) / 100.0) * 2.45;
    out.level = std::min(1.0, std::pow((out.rawRms / 9500.0) * sensMul, 0.72));

    constexpr int Window = 256;
    QVector<double> windowed(Window);
    for (int i = 0; i < Window; ++i) {
        const double hann = 0.5 - 0.5 * std::cos(2.0 * M_PI * i / (Window - 1));
        windowed[i] = (mono[Frames - Window + i] / 32768.0) * hann;
    }
    constexpr double invLength = 2.0 / Window;
    for (int i = 0; i < MusicBandCount; ++i) {
        const double coeff = 2.0 * std::cos(2.0 * M_PI * BandFrequencies[i] / 16000.0);
        double s1 = 0;
        double s2 = 0;
        for (double value : windowed) {
            const double s0 = value + coeff * s1 - s2;
            s2 = s1;
            s1 = s0;
        }
        const double power = std::max(0.0, s1 * s1 + s2 * s2 - coeff * s1 * s2);
        const double magnitude = std::sqrt(power) * invLength * BandGains[i] * (4.2 * sensMul);
        out.bands[i] = std::min(1.0, std::pow(magnitude, 0.68));
    }
    return out;
}

QByteArray mixMusicTick(QVector<QByteArray> *streams, int windowBytes)
{
    QVector<int> mixed(windowBytes / 2, 0);
    bool any = false;
    for (QByteArray &pcm : *streams) {
        const int aligned = pcm.size() - (pcm.size() % 4);
        if (aligned <= 0)
            continue;
        const int take = std::min(aligned, windowBytes);
        const auto *samples = reinterpret_cast<const qint16 *>(pcm.constData());
        for (int i = 0; i < take / 2; ++i)
            mixed[i] += samples[i];
        pcm.remove(0, take);
        any = true;
    }
    if (!any)
        return {};
    QByteArray out(windowBytes, 0);
    auto *samples = reinterpret_cast<qint16 *>(out.data());
    for (int i = 0; i < mixed.size(); ++i)
        samples[i] = static_cast<qint16>(std::clamp(mixed.at(i), -32768, 32767));
    return out;
}

void MusicRenderer::setCoords(const QVector<QPoint> &coords)
{
    m_coords = coords;
}

void MusicRenderer::reset()
{
    m_env = 0;
    m_phase = 0;
    m_hueNorm = 0;
    m_bgHue = 0;
    m_spinDeg = 0;
    m_fireflyPhase = 0;
    std::fill(std::begin(m_peakRow), std::end(m_peakRow), Rows - 1);
    std::fill(std::begin(m_peakHold), std::end(m_peakHold), 0);
    m_volcanoCur = 0;
    m_volcanoVel = 0;

    const int cx = Cols / 2;
    const int cy = Rows / 2;
    m_maxRing = cy + cx + 1;
    m_rings = QVector<QVector<QPoint>>(m_maxRing);
    m_ringHues.resize(m_maxRing);
    for (int i = 0; i < m_maxRing; ++i)
        m_ringHues[i] = static_cast<double>(i) / std::max(1, m_maxRing);
    for (int r = 0; r < Rows; ++r) {
        for (int c = 0; c < Cols; ++c) {
            const int d = std::abs(r - cy) + std::abs(c - cx);
            if (d < m_maxRing)
                m_rings[d].append(QPoint(c, r));
        }
    }
}

void MusicRenderer::fillBackground(LedColor grid[Rows][Cols], int bgMode, double brightness) const
{
    if (bgMode == 0 || brightness <= 0.001)
        return;

    if (bgMode == 6 || bgMode == 7 || bgMode == 8 || bgMode == 9 || bgMode == 10 || bgMode == 11) {
        const LedColor color = scale(solidBackground(bgMode), brightness);
        for (int r = 0; r < Rows; ++r)
            for (int c = 0; c < Cols; ++c)
                grid[r][c] = color;
        return;
    }

    if (bgMode == 1) {
        for (int r = 0; r < Rows; ++r) {
            LedColor base;
            if (r < Rows / 3.0)
                base = {0, 255, 0};
            else if (r < Rows * 2.0 / 3.0)
                base = {255, 255, 0};
            else
                base = {255, 0, 0};
            const LedColor color = scale(base, brightness);
            for (int c = 0; c < Cols; ++c)
                grid[r][c] = color;
        }
        return;
    }

    if (bgMode == 2 || bgMode == 4 || bgMode == 5) {
        const double offset = bgMode == 2 ? 0.0 : m_bgHue;
        if (bgMode == 5) {
            const LedColor color = hsv(offset, 1.0, brightness);
            for (int r = 0; r < Rows; ++r)
                for (int c = 0; c < Cols; ++c)
                    grid[r][c] = color;
        } else {
            for (int c = 0; c < Cols; ++c) {
                const LedColor color = hsv((offset + (static_cast<double>(c) / Cols) * 360.0), 1.0, brightness);
                for (int r = 0; r < Rows; ++r)
                    grid[r][c] = color;
            }
        }
    }
}

QVector<LedColor> MusicRenderer::render(double amp, const QVector<double> &bands, const MusicConfig &config)
{
    LedColor grid[Rows][Cols];
    for (auto &row : grid)
        for (LedColor &cell : row)
            cell = {0, 0, 0};

    // The prototype advances the moving backgrounds once per frame, and 0.14.3
    // calls render once per 50 ms tick as well.
    if (config.bgMode == 4 || config.bgMode == 5)
        m_bgHue = std::fmod(m_bgHue + 2.0, 360.0);
    fillBackground(grid, config.bgMode, config.bgBrightness / 100.0);

    const double c = std::clamp(amp, 0.0, 1.0);
    const int sens = std::clamp(config.sensitivity, 1, 100);

    if (c <= 0.004) {
        m_env *= 0.78;
        if (config.mode == 13 || config.mode == 101) {
            for (int x = 0; x < Cols; ++x) {
                if (m_peakRow[x] < Rows - 1) {
                    if (m_peakHold[x] > 0)
                        --m_peakHold[x];
                    else
                        ++m_peakRow[x];
                    if (m_peakRow[x] < Rows - 1)
                        grid[m_peakRow[x]][x] = hsv((x * 22.0 + m_hueNorm * 360.0), 1.0, 0.85);
                }
            }
        }
    } else {
        switch (config.mode) {
        case 101: pipewireDft(grid, c, bands, sens); break;
        case 22: twoHearts(grid, c, sens); break;
        case 14: spiralDust(grid, c, sens); break;
        case 15: volcano(grid, c, sens); break;
        case 16: lightArrow(grid, c, sens); break;
        case 18: cocoonRings(grid, c, sens); break;
        case 19: tuningFork(grid, c, sens); break;
        case 17: fireflies(grid, c, sens); break;
        case 20: curvedTrack(grid, c, sens); break;
        case 21: rowWave(grid, c, sens); break;
        case 4: curvatureSteps(grid, c, bands, sens); break;
        default: danceBars(grid, c, bands, sens); break;
        }
    }

    QVector<LedColor> colors;
    colors.reserve(m_coords.size());
    for (const QPoint &point : m_coords)
        colors.append(grid[point.y()][point.x()]);
    return colors;
}

void MusicRenderer::pipewireDft(LedColor grid[Rows][Cols], double c, const QVector<double> &bands, int sens)
{
    m_hueNorm = std::fmod(m_hueNorm + 0.008, 1.0);
    const double gain = 0.55 + (sens / 100.0) * 1.15;
    for (int x = 0; x < Cols; ++x) {
        const double value = x < bands.size() ? bands.at(x) : c;
        const int h = std::clamp(static_cast<int>(std::lround(std::min(1.0, value * gain) * Rows)), 0, Rows);
        const double barHue = (static_cast<double>(x) / Cols * 280.0 + m_hueNorm * 360.0);
        for (int k = 0; k < h; ++k) {
            const int y = Rows - 1 - k;
            grid[y][x] = hsv(barHue + k * 10.0, 1.0, 1.0);
        }
        const int top = h > 0 ? std::max(0, Rows - h) : Rows - 1;
        if (top <= m_peakRow[x]) {
            m_peakRow[x] = top;
            m_peakHold[x] = 6;
        } else if (m_peakHold[x] > 0) {
            --m_peakHold[x];
        } else if (m_peakRow[x] < Rows - 1) {
            ++m_peakRow[x];
        }
        if (h > 0 || m_peakRow[x] < Rows - 1)
            grid[m_peakRow[x]][x] = {255, 255, 255};
    }
}

void MusicRenderer::danceBars(LedColor grid[Rows][Cols], double c, const QVector<double> &bands, int sens)
{
    const double alpha = std::max(0.12, sens / 100.0);
    m_env += (c - m_env) * alpha;
    m_phase += sens / 1000.0;
    for (int x = 0; x < Cols; ++x) {
        const double xn = static_cast<double>(x) / Cols;
        double wave = 0.22
            + 0.28 * std::cos(xn * Pi)
            + 0.20 * std::sin(m_phase * Pi * 1.8 + x * 0.7)
            + 0.15 * std::sin(m_phase * Pi * 0.9 + x * 1.3);
        wave = std::clamp(wave, 0.0, 1.15);
        const double real = x < bands.size() ? bands.at(x) : m_env;
        const double level = 0.55 * real + 0.45 * (m_env * wave);
        const int h = std::clamp(static_cast<int>(std::lround(level * (0.65 + sens / 85.0) * Rows)), 0, Rows);
        for (int k = 0; k < h; ++k) {
            const int y = Rows - 1 - k;
            const double hue = std::fmod(140.0 + k * 34.0 + x * 6.0, 360.0);
            grid[y][x] = hsv(hue, 1.0, 1.0);
        }
        const int top = h > 0 ? std::max(0, Rows - h) : Rows - 1;
        if (h > 0 && top <= m_peakRow[x]) {
            m_peakRow[x] = top;
            m_peakHold[x] = 5;
        } else if (m_peakHold[x] > 0) {
            --m_peakHold[x];
        } else if (m_peakRow[x] < Rows - 1) {
            ++m_peakRow[x];
        }
        if (m_peakRow[x] < Rows - 1 || h > 0)
            grid[m_peakRow[x]][x] = {255, 90, 180};
    }
}

void MusicRenderer::twoHearts(LedColor grid[Rows][Cols], double c, int sens)
{
    m_env += (c - m_env) * std::max(0.15, sens / 100.0);
    const double u = std::min(1.0, m_env);
    m_hueNorm = std::fmod(m_hueNorm + 0.008, 1.0);
    const double hue = m_hueNorm * 360.0;
    const LedColor heart = hsv(hue, 1.0, std::min(1.0, 0.55 + u * 0.45));
    const LedColor bar = hsv(hue + 180.0, 1.0, 1.0);
    const int barLength = std::clamp(static_cast<int>(std::lround((u + sens / 1000.0) * Cols)), 0, Cols);
    for (int midRow : {2, 3}) {
        for (int k = 0; k < barLength; ++k) {
            const int x = Cols - 1 - k;
            if (x >= 0)
                grid[midRow][x] = bar;
        }
    }
    for (const QPoint &point : Hearts) {
        if (point.y() >= 0 && point.y() < Rows && point.x() >= 0 && point.x() < Cols)
            grid[point.y()][point.x()] = heart;
    }
}

void MusicRenderer::spiralDust(LedColor grid[Rows][Cols], double c, int sens)
{
    m_env += (c - m_env) * std::max(0.15, sens / 100.0);
    m_spinDeg = std::fmod(m_spinDeg + 5.0, 360.0);
    const double cx = Cols / 2.0 - 0.5;
    const double cy = Rows / 2.0 - 0.5;
    const double maxR = std::hypot(cx, cy) * std::max(0.2, std::min(1.0, m_env * 1.25));
    const LedColor arms[] = { {0, 255, 0}, {0, 120, 255}, {255, 230, 0}, {255, 40, 80} };
    const double baseAngles[] = { 0.0, 45.0, 90.0, 135.0 };
    for (int idx = 0; idx < 4; ++idx) {
        const double ang = -(baseAngles[idx] + m_spinDeg) * Pi / 180.0;
        const double dx = std::cos(ang) * 1.6;
        const double dy = std::sin(ang) * 0.9;
        const int steps = static_cast<int>(maxR * 2.0) + 1;
        for (int s = -steps; s <= steps; ++s) {
            const double t = s * 0.5;
            const int x = static_cast<int>(std::lround(cx + dx * t));
            const int y = static_cast<int>(std::lround(cy + dy * t));
            if (x >= 0 && x < Cols && y >= 0 && y < Rows)
                grid[y][x] = arms[idx];
        }
    }
}

void MusicRenderer::volcano(LedColor grid[Rows][Cols], double c, int sens)
{
    m_hueNorm = std::fmod(m_hueNorm + 0.01, 1.0);
    const double baseHue = m_hueNorm * 360.0;
    const int target = std::clamp(static_cast<int>(std::lround(c * (0.7 + sens / 140.0) * Rows)), 0, Rows);
    if (m_volcanoVel > 0) {
        --m_volcanoVel;
        m_volcanoCur = std::min(Rows, m_volcanoCur + 1);
    } else if (m_volcanoVel < 0) {
        ++m_volcanoVel;
        m_volcanoCur = std::max(0, m_volcanoCur - 1);
    } else {
        m_volcanoVel = target - m_volcanoCur;
    }
    const int h = std::min(Rows, std::max(c > 0.04 ? 1 : 0, m_volcanoCur));
    const int wLeft[] = { 3, 3, 2, 2, 2, 1 };
    const int wRight[] = { 4, 3, 3, 3, 2, 1 };
    const LedColor c0 = hsv(baseHue, 1.0, 1.0);
    const LedColor c1 = hsv(baseHue + 120.0, 1.0, 1.0);
    const LedColor c2 = hsv(baseHue + 240.0, 1.0, 1.0);
    for (int k = 0; k < h; ++k) {
        const int y = Rows - 1 - k;
        const int wl = wLeft[k];
        const int wr = wRight[k];
        for (int x = 0; x < std::min(Cols, wl); ++x)
            grid[y][x] = c0;
        for (int x = std::max(0, Cols - wr); x < Cols; ++x)
            grid[y][x] = c2;
        const int midLeft = wl;
        const int midRight = Cols - wr - 1;
        if (midRight >= midLeft) {
            const int span = std::max(1, static_cast<int>(std::lround((midRight - midLeft + 1) * (1.0 - static_cast<double>(k) / std::max(1, h)))));
            const int center = (midLeft + midRight) / 2;
            for (int x = std::max(midLeft, center - span / 2); x <= std::min(midRight, center + span / 2); ++x)
                grid[y][x] = c1;
        }
    }
}

void MusicRenderer::lightArrow(LedColor grid[Rows][Cols], double c, int sens)
{
    m_env += (c - m_env) * std::max(0.15, sens / 100.0);
    const double u = std::min(1.0, m_env);
    const int reachX = static_cast<int>(std::ceil(Cols * u));
    const int reachY = static_cast<int>(std::ceil(Rows * u));
    m_hueNorm = std::fmod(m_hueNorm + 0.008, 1.0);
    const double h0 = m_hueNorm * 360.0;
    if (reachX <= 0)
        return;

    const int startX = std::max(0, Cols - reachX);
    for (int x = startX; x < Cols; ++x)
        grid[0][x] = hsv(h0 + (static_cast<double>(x) / Cols) * 120.0, 1.0, 1.0);
    for (int y = 0; y < reachY; ++y)
        grid[y][Cols - 1] = hsv(h0 + 60.0 + (static_cast<double>(y) / Rows) * 120.0, 1.0, 1.0);

    const int dx = (Cols - 1) - startX;
    const int dy = -(Rows - 1);
    const int steps = std::max({ std::abs(dx), std::abs(dy), 1 });
    for (int s = 0; s <= steps; ++s) {
        const int px = static_cast<int>(std::lround(startX + dx * (static_cast<double>(s) / steps)));
        const int py = static_cast<int>(std::lround((Rows - 1) + dy * (static_cast<double>(s) / steps)));
        const LedColor color = hsv(h0 + 180.0 * (static_cast<double>(s) / steps), 1.0, 1.0);
        for (int ox : { -1, 0 }) {
            const int x = px + ox;
            if (x >= 0 && x < Cols && py >= 0 && py < Rows)
                grid[py][x] = color;
        }
    }
}

void MusicRenderer::cocoonRings(LedColor grid[Rows][Cols], double c, int sens)
{
    m_env += (c - m_env) * std::max(0.18, sens / 100.0);
    m_hueNorm = std::fmod(m_hueNorm + 0.012, 1.0);
    const int active = std::min(m_maxRing, std::max(1, static_cast<int>(std::lround(m_env * m_maxRing))));
    for (int ring = 0; ring < active; ++ring) {
        const LedColor color = hsv((m_ringHues.at(ring) + m_hueNorm) * 360.0, 1.0, 1.0);
        for (const QPoint &point : m_rings.at(ring))
            grid[point.y()][point.x()] = color;
    }
}

void MusicRenderer::tuningFork(LedColor grid[Rows][Cols], double c, int sens)
{
    m_phase = std::fmod(m_phase + 0.45, Pi * 2.0);
    m_hueNorm = std::fmod(m_hueNorm + 0.02, 1.0);
    const double scaleFactor = (1.0 + c * 2.0) * std::max(0.35, sens / 55.0);
    for (int x = 0; x < Cols; ++x) {
        const double damping = 1.0 - std::pow(static_cast<double>(x) / (Cols - 1), 0.85);
        const int disp = static_cast<int>(std::lround(std::sin(m_phase + (static_cast<double>(x) / Cols) * Pi * 2.0) * scaleFactor * damping));
        const LedColor color = hsv((static_cast<double>(x) / Cols) * 360.0 + m_hueNorm * 360.0, 1.0, 1.0);
        for (int baseRow : {2, 3}) {
            const int y = baseRow + disp;
            if (y >= 0 && y < Rows)
                grid[y][x] = color;
            const int trailCount = std::min(3, std::abs(disp));
            for (int trail = 1; trail <= trailCount; ++trail) {
                const int ty = baseRow + (disp > 0 ? 1 : -1) * trail;
                if (ty >= 0 && ty < Rows && ty != y)
                    grid[ty][x] = scale(color, (1.0 - trail / 4.0) * 0.55);
            }
        }
    }
}

void MusicRenderer::fireflies(LedColor grid[Rows][Cols], double c, int sens)
{
    m_env += (c - m_env) * std::max(0.15, sens / 100.0);
    const double u = std::max(0.0, std::min(1.0, m_env));
    m_fireflyPhase = std::fmod(m_fireflyPhase + 0.14, Pi * 2.0);
    m_hueNorm = std::fmod(m_hueNorm + 0.008 + u * 0.01, 1.0);
    const double h0 = m_hueNorm * 360.0;
    const LedColor c1 = hsv(h0 + u * 60.0, 1.0, 1.0);
    const LedColor c2 = hsv(h0 + 180.0 + u * 60.0, 1.0, 1.0);
    const int mid = Cols / 2;
    const int length = std::max(2, std::min(Rows, static_cast<int>(std::lround(1.5 + u * (Rows - 1)))));
    const int spread = static_cast<int>(std::lround(u * 4.0));
    for (int step = 0; step < length; ++step) {
        const int wobble = static_cast<int>(std::lround(std::sin(m_fireflyPhase + step * 0.7) * u * 1.5));
        const int x1 = mid - 1 - spread - step / 2 + wobble;
        const int x2 = mid + spread + step / 2 - wobble;
        const double fade = std::max(0.35, 1.0 - step * 0.12);
        if (step >= 0 && step < Rows) {
            for (int ox : { 0, 1 }) {
                if (x1 + ox >= 0 && x1 + ox < Cols)
                    grid[step][x1 + ox] = scale(c1, fade);
                if (x2 + ox >= 0 && x2 + ox < Cols)
                    grid[step][x2 + ox] = scale(c2, fade);
            }
        }
    }
}

void MusicRenderer::curvedTrack(LedColor grid[Rows][Cols], double c, int sens)
{
    m_env += (c - m_env) * 0.25;
    const double u = std::min(1.0, m_env);
    m_phase = std::fmod(m_phase + 0.45, Pi * 2.0);
    m_hueNorm = std::fmod(m_hueNorm + 0.02, 1.0);
    const int activeWidth = std::max(4, static_cast<int>(std::lround(4 + (Cols - 4) * u)));
    const int startX = Cols - activeWidth;
    for (int x = startX; x < Cols; ++x) {
        const double damping = 1.0 - std::pow(static_cast<double>(x) / (Cols - 1), 1.15);
        const double ampY = (1.2 + u * 1.6) * std::max(0.35, sens / 55.0) * damping;
        const int disp = static_cast<int>(std::lround(std::sin(m_phase + (static_cast<double>(x) / Cols) * Pi * 2.0) * ampY));
        const LedColor color = hsv((static_cast<double>(x) / Cols) * 360.0 + m_hueNorm * 360.0, 1.0, 1.0);
        for (int baseRow : {2, 3}) {
            const int y = baseRow + disp;
            if (y >= 0 && y < Rows)
                grid[y][x] = color;
        }
    }
}

void MusicRenderer::rowWave(LedColor grid[Rows][Cols], double c, int sens)
{
    m_env += (c - m_env) * (sens / 100.0 * 0.8);
    const double u = std::min(1.0, m_env);
    m_phase = std::fmod(m_phase + 0.06, Pi * 2.0);
    m_hueNorm = std::fmod(m_hueNorm + 0.01, 1.0);
    for (int r = 0; r < Rows; ++r) {
        const double seed = r * 2.35 + m_phase * 3.0;
        const double mod = 0.35 * (0.5 + 0.5 * std::sin(seed)) + 0.65 * (0.5 + 0.5 * std::sin(seed * 1.618));
        const int length = std::clamp(static_cast<int>(std::lround(u * Cols * 1.25 * mod)), 0, Cols);
        const LedColor color = hsv(m_hueNorm * 360.0 + (static_cast<double>(r) / Rows) * 180.0, 1.0, 1.0);
        for (int x = 0; x < length; ++x)
            grid[r][x] = color;
    }
}

void MusicRenderer::curvatureSteps(LedColor grid[Rows][Cols], double c, const QVector<double> &bands, int sens)
{
    m_env += (c - m_env) * std::max(0.15, sens / 100.0);
    m_phase += sens / 1000.0;
    m_hueNorm = std::fmod(m_hueNorm + 0.01, 1.0);
    for (int x = 0; x < Cols; ++x) {
        const double xn = static_cast<double>(x) / Cols;
        double curve = 0.22
            + 0.30 * std::cos(xn * Pi)
            + 0.22 * std::sin(m_phase * Pi * 1.8 + x * 0.7)
            + 0.20 * std::sin(x * 2.1 + m_phase * 3.2);
        curve = std::clamp(curve, 0.0, 1.2);
        const double value = x < bands.size() ? bands.at(x) : m_env;
        const int h = std::clamp(static_cast<int>(std::lround((0.5 * value + 0.5 * m_env * curve) * (0.7 + sens / 75.0) * Rows)), 0, Rows);
        const LedColor color = hsv(m_hueNorm * 360.0 + xn * 300.0, 1.0, 1.0);
        for (int k = 0; k < h; ++k)
            grid[Rows - 1 - k][x] = color;
    }
}
