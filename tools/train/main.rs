//! The trainer for his motor net: proximal policy optimisation (Schulman et al. 2017, arXiv:1707.06347) with
//! generalised advantage estimates (arXiv:1506.02438), written out plainly with nothing but the standard
//! library. It starts from random numbers; no recorded movement, outside weights or data go in.
//!   rustc -O -C target-cpu=native tools/train/main.rs -o build/train/trainer.exe
//!   build/train/trainer.exe <port> <processes> <rounds> <out.json> <keep.bin> [learning rate] [explore]
//! It waits for that many tools/train/practice.gd processes, and goes on from keep.bin when it exists.
use std::fs;
use std::io::{Read, Write};
use std::net::{TcpListener, TcpStream};
use std::thread;
use std::time::Instant;

const STEPS: usize = 40; // answers from each body in a round
const EPOCHS: usize = 4;
const BATCH: usize = 4096;
const GAMMA: f32 = 0.985;
const LAMBDA: f32 = 0.95;
const CLIP: f32 = 0.2;
const KL_WANT: f32 = 0.016;
const ENTROPY: f32 = 0.002;
const REWARD: f32 = 0.05; // so that what a place is worth comes to a few units
const WARM: usize = 10; // rounds in which only the sense of what a place is worth learns, so a changed worth does not wreck what he can do
const MIRROR: bool = true;
const AGREE: f32 = 2.0; // how strongly his left and right are to answer alike

struct Rng(u64);
impl Rng {
    fn next(&mut self) -> f32 {
        self.0 ^= self.0 << 13;
        self.0 ^= self.0 >> 7;
        self.0 ^= self.0 << 17;
        ((self.0 >> 40) as f32 + 0.5) / 16777216.0
    }
    fn normal(&mut self) -> f32 {
        (-2.0 * self.next().ln()).sqrt() * (std::f32::consts::TAU * self.next()).cos()
    }
}

fn dot(a: &[f32], b: &[f32]) -> f32 {
    let mut lanes = [0f32; 16];
    let (ca, cb) = (a.chunks_exact(16), b.chunks_exact(16));
    let rest: f32 = ca.remainder().iter().zip(cb.remainder()).map(|(x, y)| x * y).sum();
    for (x, y) in ca.zip(cb) {
        for i in 0..16 {
            lanes[i] += x[i] * y[i];
        }
    }
    lanes.iter().sum::<f32>() + rest
}
fn axpy(k: f32, x: &[f32], y: &mut [f32]) {
    for (a, b) in x.iter().zip(y.iter_mut()) {
        *b += k * a;
    }
}

#[derive(Clone)]
struct Net {
    sizes: Vec<usize>,
    w: Vec<f32>, // layer by layer, a row for each node: its inputs, then its bias
}
impl Net {
    fn new(sizes: &[usize], last: f32, rng: &mut Rng) -> Net {
        let mut w = vec![];
        for l in 0..sizes.len() - 1 {
            let k = if l + 2 == sizes.len() { last } else { 1.0 } / (sizes[l] as f32).sqrt();
            for _ in 0..sizes[l + 1] {
                for _ in 0..sizes[l] {
                    w.push(rng.normal() * k);
                }
                w.push(0.0);
            }
        }
        Net { sizes: sizes.to_vec(), w }
    }
    fn forward(&self, x: &[f32], acts: &mut Vec<Vec<f32>>) {
        acts.clear();
        acts.push(x.to_vec());
        let mut at = 0;
        let layers = self.sizes.len() - 1;
        for l in 0..layers {
            let n = self.sizes[l];
            let mut out = Vec::with_capacity(self.sizes[l + 1]);
            for _ in 0..self.sizes[l + 1] {
                let s = dot(&self.w[at..at + n], &acts[l]) + self.w[at + n];
                out.push(if l + 1 < layers { s.tanh() } else { s });
                at += n + 1;
            }
            acts.push(out);
        }
    }
    fn backward(&self, acts: &[Vec<f32>], mut d: Vec<f32>, grad: &mut [f32]) {
        let mut end = self.w.len();
        for l in (0..self.sizes.len() - 1).rev() {
            let n = self.sizes[l];
            let start = end - self.sizes[l + 1] * (n + 1);
            let mut below = vec![0f32; n];
            for j in 0..self.sizes[l + 1] {
                let at = start + j * (n + 1);
                axpy(d[j], &acts[l], &mut grad[at..at + n]);
                grad[at + n] += d[j];
                if l > 0 {
                    axpy(d[j], &self.w[at..at + n], &mut below);
                }
            }
            if l > 0 {
                for i in 0..n {
                    below[i] *= 1.0 - acts[l][i] * acts[l][i];
                }
            }
            d = below;
            end = start;
        }
    }
}

struct Adam {
    m: Vec<f32>,
    v: Vec<f32>,
    t: i32,
}
impl Adam {
    fn new(n: usize) -> Adam {
        Adam { m: vec![0.0; n], v: vec![0.0; n], t: 0 }
    }
    fn step(&mut self, w: &mut [f32], g: &[f32], lr: f32) {
        self.t += 1;
        let (a, b) = (1.0 - 0.9f32.powi(self.t), 1.0 - 0.999f32.powi(self.t));
        for i in 0..w.len() {
            self.m[i] = 0.9 * self.m[i] + 0.1 * g[i];
            self.v[i] = 0.999 * self.v[i] + 0.001 * g[i] * g[i];
            w[i] -= lr * (self.m[i] / a) / ((self.v[i] / b).sqrt() + 1e-7);
        }
    }
}

struct Seen {
    mean: Vec<f64>,
    var: Vec<f64>,
    n: f64,
}
impl Seen {
    fn scale(&self) -> (Vec<f32>, Vec<f32>) {
        (self.mean.iter().map(|x| *x as f32).collect(), self.var.iter().map(|v| (1.0 / (v.sqrt() + 0.02)) as f32).collect())
    }
    fn add(&mut self, rows: &[f32], dim: usize) {
        let n = (rows.len() / dim) as f64;
        for i in 0..dim {
            let m = rows.iter().skip(i).step_by(dim).map(|x| *x as f64).sum::<f64>() / n;
            let v = rows.iter().skip(i).step_by(dim).map(|x| (*x as f64 - m).powi(2)).sum::<f64>() / n;
            let total = self.n + n;
            let d = m - self.mean[i];
            self.var[i] = (self.var[i] * self.n + v * n + d * d * self.n * n / total) / total;
            self.mean[i] += d * n / total;
        }
        self.n = (self.n + n).min(5e6);
    }
}

fn read_f32(s: &mut TcpStream, n: usize) -> Vec<f32> {
    let mut b = vec![0u8; n * 4];
    s.read_exact(&mut b).expect("a practice process has gone");
    b.chunks_exact(4).map(|c| f32::from_le_bytes([c[0], c[1], c[2], c[3]])).collect()
}
fn bytes(x: &[f32]) -> Vec<u8> {
    x.iter().flat_map(|v| v.to_le_bytes()).collect()
}
fn base64(b: &[u8]) -> String {
    const T: &[u8] = b"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
    let mut out = String::new();
    for c in b.chunks(3) {
        let n = (c[0] as u32) << 16 | (*c.get(1).unwrap_or(&0) as u32) << 8 | *c.get(2).unwrap_or(&0) as u32;
        for i in 0..4 {
            out.push(if i <= c.len() { T[(n >> (18 - 6 * i) & 63) as usize] as char } else { '=' });
        }
    }
    out
}

/// What one practice process did in a round, body by body within each step.
struct Took {
    obs: Vec<f32>,
    act: Vec<f32>,
    logp: Vec<f32>,
    value: Vec<f32>, // one step more than the rest
    reward: Vec<f32>,
    over: Vec<f32>,
    told: Vec<f32>,
}

struct Worker {
    wire: TcpStream,
    n: usize,
    rng: Rng,
    pending: Vec<f32>,
}

fn normal(x: &[f32], mean: &[f32], scale: &[f32]) -> Vec<f32> {
    (0..x.len()).map(|i| ((x[i] - mean[i]) * scale[i]).clamp(-5.0, 5.0)).collect()
}

fn main() {
    let args: Vec<String> = std::env::args().collect();
    let many: usize = args[2].parse().unwrap();
    let rounds: usize = args[3].parse().unwrap();
    let (out_path, keep_path) = (&args[4], &args[5]);
    let mut lr: f32 = args.get(6).map_or(3e-4, |s| s.parse().unwrap());
    let listener = TcpListener::bind(("127.0.0.1", args[1].parse::<u16>().unwrap())).unwrap();
    let mut workers = vec![];
    let (mut od, mut ad) = (0, 0);
    let mut maps: Vec<Vec<f32>> = vec![];
    for k in 0..many {
        let (mut wire, _) = listener.accept().unwrap();
        wire.set_nodelay(true).unwrap();
        let head: Vec<usize> = read_f32(&mut wire, 3).iter().map(|x| x.to_bits() as usize).collect();
        od = head[0];
        ad = head[1];
        maps = vec![read_f32(&mut wire, od), read_f32(&mut wire, od), read_f32(&mut wire, ad), read_f32(&mut wire, ad)];
        workers.push(Worker { wire, n: head[2], rng: Rng(0x9E3779B97F4A7C15 ^ ((k as u64 + 1) * 0xA24BAED4963EE407)), pending: vec![] });
    }
    let map = |x: &[f32], w: &[f32], s: &[f32]| -> Vec<f32> { (0..x.len()).map(|i| x[w[i].to_bits() as usize] * s[i]).collect() };
    let mut rng = Rng(88172645463325252);
    let mut pi = Net::new(&[od, 128, 64, ad], 0.05, &mut rng);
    let mut vf = Net::new(&[od, 192, 96, 1], 1.0, &mut rng);
    let mut logstd = vec![-1.8f32; ad];
    let mut seen = Seen { mean: vec![0.0; od], var: vec![1.0; od], n: 1e-3 };
    if let Ok(b) = fs::read(keep_path) {
        let all: Vec<f32> = b.chunks_exact(4).map(|c| f32::from_le_bytes([c[0], c[1], c[2], c[3]])).collect();
        let mut at = 0;
        let mut take = |n: usize| {
            at += n;
            all[at - n..at].to_vec()
        };
        pi.w = take(pi.w.len());
        vf.w = take(vf.w.len());
        let explore = args.get(7).map_or(false, |s| s == "explore"); // try new things, or else polish what he can do
        logstd = take(ad).iter().map(|x| if explore { x.max(-2.0) } else { x.min(-2.2) }).collect();
        seen.mean = take(od).iter().map(|x| *x as f64).collect();
        seen.var = take(od).iter().map(|x| *x as f64).collect();
        seen.n = 1e6;
        println!("going on from {keep_path}");
    }
    let (mut opt_pi, mut opt_vf, mut opt_sd) = (Adam::new(pi.w.len()), Adam::new(vf.w.len()), Adam::new(ad));
    let started = Instant::now();
    let mut tally: std::collections::BTreeMap<i32, (f32, f32)> = Default::default();
    let mut since = (0f32, 0f32);
    for round in 0..rounds {
        let (mean, scale) = seen.scale();
        let t0 = Instant::now();
        let took: Vec<Took> = thread::scope(|sc| {
            let (pi, vf, mean, scale, logstd) = (&pi, &vf, &mean, &scale, &logstd);
            let hands: Vec<_> = workers.iter_mut().map(|w| sc.spawn(move || {
                let n = w.n;
                let mut t = Took { obs: vec![], act: vec![], logp: vec![], value: vec![], reward: vec![], over: vec![], told: vec![] };
                let mut acts = vec![];
                if w.pending.is_empty() {
                    w.pending = read_f32(&mut w.wire, n * (od + 3));
                }
                for step in 0..=STEPS {
                    let mut answer = Vec::with_capacity(n * ad);
                    for i in 0..n {
                        let o = &w.pending[i * od..(i + 1) * od];
                        let x = normal(o, mean, scale);
                        vf.forward(&x, &mut acts);
                        t.value.push(acts.last().unwrap()[0]);
                        if step == STEPS {
                            continue;
                        }
                        t.obs.extend_from_slice(o);
                        pi.forward(&x, &mut acts);
                        let mut lp = 0.0;
                        for k in 0..ad {
                            let e = w.rng.normal();
                            answer.push(acts.last().unwrap()[k] + e * logstd[k].exp());
                            lp += -0.5 * e * e - logstd[k];
                        }
                        t.logp.push(lp);
                    }
                    if step == STEPS {
                        break;
                    }
                    w.wire.write_all(&bytes(&answer)).unwrap();
                    t.act.extend(answer);
                    w.pending = read_f32(&mut w.wire, n * (od + 3));
                    let rest = &w.pending[n * od..];
                    t.reward.extend_from_slice(&rest[..n]);
                    t.over.extend_from_slice(&rest[n..2 * n]);
                    t.told.extend_from_slice(&rest[2 * n..]);
                }
                t
            })).collect();
            hands.into_iter().map(|h| h.join().unwrap()).collect()
        });
        let t_play = t0.elapsed().as_secs_f32();
        let (mut obs, mut act, mut logp, mut adv, mut ret) = (vec![], vec![], vec![], vec![], vec![]);
        for (w, t) in workers.iter().zip(&took) {
            let n = w.n;
            let mut gain = vec![0f32; n * STEPS];
            for i in 0..n {
                let mut g = 0.0;
                for s in (0..STEPS).rev() {
                    let at = s * n + i;
                    let ended = t.over[at] > 0.5; // time ran out: value the place he was in
                    let next = if ended { t.value[at] } else { t.value[at + n] };
                    let d = t.reward[at] * REWARD + GAMMA * next - t.value[at];
                    g = d + if ended { 0.0 } else { GAMMA * LAMBDA * g };
                    gain[at] = g;
                }
            }
            for at in 0..n * STEPS {
                adv.push(gain[at]);
                ret.push(gain[at] + t.value[at]);
                since.0 += t.reward[at];
                since.1 += 1.0;
                if t.told[at] >= 0.0 {
                    let kind = (t.told[at] / 10.0 + 0.001) as i32;
                    let e = tally.entry(kind).or_insert((0.0, 0.0));
                    e.0 += ((t.told[at] - kind as f32 * 10.0) > 0.7) as i32 as f32;
                    e.1 += 1.0;
                }
            }
            obs.extend_from_slice(&t.obs);
            act.extend_from_slice(&t.act);
            logp.extend_from_slice(&t.logp);
        }
        let real = adv.len();
        let am = adv.iter().sum::<f32>() / real as f32;
        let asd = (adv.iter().map(|x| (x - am).powi(2)).sum::<f32>() / real as f32).sqrt() + 1e-6;
        adv.iter_mut().for_each(|x| *x = (*x - am) / asd);
        if MIRROR {
            // the mirror image of what he meant to do: his other side is only asked to agree with it
            let mut acts = vec![];
            for i in 0..real {
                pi.forward(&normal(&obs[i * od..(i + 1) * od], &mean, &scale), &mut acts);
                let o = map(&obs[i * od..(i + 1) * od], &maps[0], &maps[1]);
                let a = map(acts.last().unwrap(), &maps[2], &maps[3]);
                logp.push(0.0);
                obs.extend(o);
                act.extend(a);
                adv.push(adv[i]);
                ret.push(ret[i]);
            }
        }
        let total = adv.len();
        let norm: Vec<f32> = (0..total).flat_map(|i| normal(&obs[i * od..(i + 1) * od], &mean, &scale)).collect();
        let mut order: Vec<usize> = (0..total).collect();
        let (mut kl_sum, mut kl_n, mut v_err) = (0f32, 0f32, 0f32);
        'learn: for _ in 0..EPOCHS {
            for i in (1..total).rev() {
                order.swap(i, (rng.next() * (i + 1) as f32) as usize % (i + 1));
            }
            for batch in order.chunks(BATCH) {
                let threads = 14;
                let parts: Vec<_> = thread::scope(|sc| {
                    let (pi, vf, norm, act, logp, adv, ret, logstd) = (&pi, &vf, &norm, &act, &logp, &adv, &ret, &logstd);
                    let hs: Vec<_> = batch.chunks(batch.len().div_ceil(threads)).map(|part| sc.spawn(move || {
                        let mut gp = vec![0f32; pi.w.len()];
                        let mut gv = vec![0f32; vf.w.len()];
                        let mut gs = vec![0f32; ad];
                        let (mut kl, mut ve) = (0f32, 0f32);
                        let mut acts = vec![];
                        for &i in part {
                            let x = &norm[i * od..(i + 1) * od];
                            let a = &act[i * ad..(i + 1) * ad];
                            pi.forward(x, &mut acts);
                            let mu = acts.last().unwrap().clone();
                            if i >= real {
                                let d = (0..ad).map(|k| AGREE * (mu[k] - a[k])).collect();
                                pi.backward(&acts, d, &mut gp);
                                vf.forward(x, &mut acts);
                                let e = acts.last().unwrap()[0] - ret[i];
                                ve += e * e;
                                vf.backward(&acts, vec![e.clamp(-10.0, 10.0)], &mut gv);
                                continue;
                            }
                            let mut lp = 0.0;
                            for k in 0..ad {
                                let e = (a[k] - mu[k]) * (-logstd[k]).exp();
                                lp += -0.5 * e * e - logstd[k];
                            }
                            let ratio = (lp - logp[i]).clamp(-10.0, 10.0).exp();
                            kl += 2.0 * (ratio - 1.0 - (lp - logp[i])); // half of them count
                            let g = adv[i];
                            let clipped = (g > 0.0 && ratio > 1.0 + CLIP) || (g < 0.0 && ratio < 1.0 - CLIP);
                            let push = if clipped { 0.0 } else { g * ratio };
                            let mut d = vec![0f32; ad];
                            for k in 0..ad {
                                let iv = (-2.0 * logstd[k]).exp();
                                let e = a[k] - mu[k];
                                // the last term keeps answers from wandering far past the end of a range
                                d[k] = -push * e * iv + 0.01 * (mu[k] - mu[k].clamp(-1.1, 1.1));
                                gs[k] += -push * (e * e * iv - 1.0) - ENTROPY;
                            }
                            pi.backward(&acts, d, &mut gp);
                            vf.forward(x, &mut acts);
                            let e = acts.last().unwrap()[0] - ret[i];
                            ve += e * e;
                            vf.backward(&acts, vec![e.clamp(-10.0, 10.0)], &mut gv);
                        }
                        (gp, gv, gs, kl, ve)
                    })).collect();
                    hs.into_iter().map(|h| h.join().unwrap()).collect()
                });
                let n = batch.len() as f32;
                let mut it = parts.into_iter();
                let (mut gp, mut gv, mut gs, mut kl, mut ve) = it.next().unwrap();
                for (a, b, c, k, v) in it {
                    axpy(1.0, &a, &mut gp);
                    axpy(1.0, &b, &mut gv);
                    axpy(1.0, &c, &mut gs);
                    kl += k;
                    ve += v;
                }
                kl_sum += kl / n;
                kl_n += 1.0;
                v_err += ve / n;
                if kl / n > KL_WANT * 4.0 {
                    lr = (lr / 1.5).max(1e-5);
                    break 'learn;
                }
                for g in [&mut gp, &mut gv, &mut gs] {
                    g.iter_mut().for_each(|x| *x /= n);
                    let len = dot(g, g).sqrt();
                    if len > 1.0 {
                        g.iter_mut().for_each(|x| *x /= len);
                    }
                }
                if round >= WARM {
                    opt_pi.step(&mut pi.w, &gp, lr);
                }
                opt_vf.step(&mut vf.w, &gv, 5e-4);
                if round >= WARM {
                    opt_sd.step(&mut logstd, &gs, lr);
                }
                logstd.iter_mut().for_each(|x| *x = x.clamp(-2.7, -0.3));
            }
        }
        let kl = kl_sum / kl_n;
        if kl > KL_WANT * 1.5 {
            lr = (lr / 1.2).max(1e-5);
        } else if kl < KL_WANT / 1.5 && round >= WARM {
            lr = (lr * 1.1).min(1e-3);
        }
        seen.add(&obs, od);
        if round % 20 == 19 {
            let told: Vec<String> = tally.iter().map(|(k, (a, b))| format!("{}{}:{:.0}%", ["stand", "fours", "front", "back", "kneel_l", "kneel_r", "sit"][(*k / 10) as usize], ["/up", "/lying", "/mid", "/switch", "/unhelped"][(*k % 10) as usize], 100.0 * a / b)).collect();
            println!("{:5} {:6.0}s worth {:.3} kl {:.4} lr {:.1e} sd {:.2} verr {:.2} play {:.2}s all {:.2}s  {}", round + 1, started.elapsed().as_secs_f32(), since.0 / since.1, kl, lr,
                logstd.iter().map(|x| x.exp()).sum::<f32>() / ad as f32, v_err / kl_n, t_play, t0.elapsed().as_secs_f32(), told.join(" "));
            tally.clear();
            since = (0.0, 0.0);
            let (mean, scale) = seen.scale();
            let mut keep = vec![];
            for part in [&pi.w, &vf.w, &logstd, &mean, &seen.var.iter().map(|x| *x as f32).collect()] {
                keep.extend(bytes(part));
            }
            if round % 500 == 499 {
                fs::write(format!("{keep_path}.{}", round + 1), &keep).unwrap();
            }
            fs::write(keep_path, keep).unwrap();
            let mut at = 0;
            let layers: Vec<String> = (0..pi.sizes.len() - 1).map(|l| {
                let n = pi.sizes[l + 1] * (pi.sizes[l] + 1);
                at += n;
                format!("\"{}\"", base64(&bytes(&pi.w[at - n..at])))
            }).collect();
            let text = format!("{{\"sizes\": {:?},\n\"mean\": \"{}\",\n\"scale\": \"{}\",\n\"layers\": [{}]}}\n", pi.sizes, base64(&bytes(&mean)), base64(&bytes(&scale)), layers.join(",\n"));
            fs::write(out_path, text).unwrap();
        }
    }
}
