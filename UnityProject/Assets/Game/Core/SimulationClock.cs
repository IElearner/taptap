// SPDX-License-Identifier: AGPL-3.0-only
using System;

namespace MerchantKnights.Core
{
    // Same accumulator and speed mapping as scheme1/Scene.lua, including its dt clamp.
    public sealed class SimulationClock
    {
        public const double WallStepSeconds = .2;
        public const double SourceTickSeconds = .1;
        public double Accumulator { get; private set; }
        public long Steps { get; private set; }
        public int DisplaySpeed { get; private set; } = 1;
        public bool Paused { get; private set; }
        public int LegacyMultiplier => DisplaySpeed * 2;

        public void SetSpeed(int speed)
        {
            if (speed != 1 && speed != 2) throw new ArgumentOutOfRangeException(nameof(speed));
            DisplaySpeed = speed;
        }
        public void RestoreLegacySpeed(long savedSpeed) => SetSpeed(savedSpeed == 4 ? 2 : 1);
        public void SetPaused(bool paused) { Paused = paused; Accumulator = 0; }
        public int Advance(double deltaSeconds, Action step)
        {
            if (double.IsNaN(deltaSeconds) || double.IsInfinity(deltaSeconds) || deltaSeconds < 0)
                throw new ArgumentOutOfRangeException(nameof(deltaSeconds));
            if (step == null) throw new ArgumentNullException(nameof(step));
            if (Paused) return 0;
            Accumulator += Math.Min(deltaSeconds, .2) * LegacyMultiplier;
            int count = 0;
            while (Accumulator >= WallStepSeconds)
            {
                step(); Steps++; count++; Accumulator -= WallStepSeconds;
            }
            return count;
        }
    }
}
