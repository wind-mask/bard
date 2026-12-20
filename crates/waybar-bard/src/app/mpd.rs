//! mpd-mpris 的 Position 可能每秒才跳一次，单次读取会把启动时机带入整首歌。
use std::sync::mpsc::{self, RecvTimeoutError, Sender};
use std::thread;
use std::time::{Duration, Instant};

use compact_str::CompactString;
use log::debug;
use zbus::blocking::{Proxy, connection, proxy};
use zbus::proxy::CacheProperties;

use super::event::AppEvent;

const SAMPLE_INTERVAL: Duration = Duration::from_millis(25);
const SAMPLE_WINDOW: Duration = Duration::from_millis(1200);
const STEP: Duration = Duration::from_secs(1);
const JITTER: Duration = Duration::from_millis(2);

pub(super) fn spawn_calibrator(player: CompactString, events: Sender<AppEvent>) -> Sender<Instant> {
    let (tx, rx) = mpsc::channel();
    thread::spawn(move || {
        if let Err(error) = calibrate(player, events, rx) {
            debug!("waybar-bard: MPD calibration unavailable: {error}");
        }
    });
    tx
}

fn calibrate(
    player: CompactString,
    events: Sender<AppEvent>,
    requests: mpsc::Receiver<Instant>,
) -> zbus::Result<()> {
    let connection = connection::Builder::session()?
        .method_timeout(Duration::from_millis(200))
        .build()?;
    let proxy = proxy::Builder::<Proxy>::new(&connection)
        .destination(player.as_str())?
        .path("/org/mpris/MediaPlayer2")?
        .interface("org.mpris.MediaPlayer2.Player")?
        .cache_properties(CacheProperties::No)
        .build()?;

    while let Ok(mut requested_at) = requests.recv() {
        let mut previous = None;
        while requested_at.elapsed() < SAMPLE_WINDOW {
            let Ok(micros) = proxy.get_property::<i64>("Position") else {
                break;
            };
            let Ok(micros) = u64::try_from(micros) else {
                break;
            };
            let now = Instant::now();
            let position = Duration::from_micros(micros);
            if let Some((last, before)) = previous
                && position.abs_diff(last) > JITTER
            {
                if let Some((position, observed_at)) = step_midpoint(last, before, position, now) {
                    debug!("waybar-bard: calibrated MPD position to {position:?}");
                    let _ = events.send(AppEvent::PositionCalibrated {
                        player: player.clone(),
                        requested_at,
                        position,
                        observed_at,
                    });
                }
                break;
            }
            previous = Some((position, now));
            match requests.recv_timeout(SAMPLE_INTERVAL) {
                Ok(newer) => {
                    requested_at = newer;
                    previous = None;
                }
                Err(RecvTimeoutError::Timeout) => {}
                Err(RecvTimeoutError::Disconnected) => return Ok(()),
            }
        }
    }
    Ok(())
}

// 在跳变时刻取前后读数的中点，相当于保留一个周期内的平均相位。
// 连续进度、拖动和间隔过大的样本都不能用来估计这个时刻。
fn step_midpoint(
    previous: Duration,
    before: Instant,
    current: Duration,
    after: Instant,
) -> Option<(Duration, Instant)> {
    let step = current.checked_sub(previous)?;
    let interval = after.duration_since(before);
    if step.abs_diff(STEP) > JITTER || interval > SAMPLE_INTERVAL * 3 {
        return None;
    }
    Some((previous + step / 2, before + interval / 2))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn staggered_instances_agree_despite_microsecond_noise() {
        let tick = Instant::now();
        let estimate = |delay_ms, noise: u64| {
            let after = tick + Duration::from_millis(delay_ms);
            let (position, observed_at) = step_midpoint(
                Duration::from_micros(109_227_003),
                after - SAMPLE_INTERVAL,
                Duration::from_micros(110_227_003 + noise),
                after,
            )
            .unwrap();
            position + (tick + STEP - observed_at)
        };
        assert!(estimate(1, 4).abs_diff(estimate(24, 1)) <= SAMPLE_INTERVAL);
        assert_eq!(estimate(12, 0), Duration::from_micros(110_727_503));
    }

    #[test]
    fn ignores_continuous_playback_seeks_and_slow_reads() {
        let now = Instant::now();
        let last = Duration::from_secs(30);
        for next in [last + SAMPLE_INTERVAL, last - STEP, last + 2 * STEP] {
            assert_eq!(step_midpoint(last, now, next, now + SAMPLE_INTERVAL), None);
        }
        assert_eq!(step_midpoint(last, now, last + STEP, now + STEP), None);
    }
}
