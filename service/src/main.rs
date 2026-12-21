// FishedIn - a native LinkedIn client for Sailfish OS.
// Copyright (C) 2026 Boris Solodki - AGPL-3.0-or-later, see LICENSE.
//
// The realtime protocol follows the one documented by the mautrix-linkedin
// bridge (pkg/linkedingo, AGPL-3.0, Sumner Evans).

//! Background service: keeps LinkedIn's realtime stream open with the
//! session saved by the application and shows a system notification for
//! each message received while the application is not running.
//!
//! It never writes the session and never logs in: without a valid session
//! it waits for the application to save one.

use std::collections::{HashMap, VecDeque};
use std::fs;
use std::io::{BufRead, BufReader, Read};
use std::path::PathBuf;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::Arc;
use std::thread;
use std::time::{Duration, Instant};

use serde_json::{json, Value};
use zbus::blocking::Connection;
use zbus::zvariant::Value as DValue;

mod texts;

const BASE: &str = "https://www.linkedin.com";
const SERVICE_VERSION: &str = "1.13.40953";
/// Bus name owned by the application while it runs.
const APP_BUS_NAME: &str = "fr.solodki.harbour-fishedin";
/// Shown in the banner and in the list of notifications, in place of the
/// generic icon of the message category.
const APP_ICON: &str = "/usr/share/icons/hicolor/172x172/apps/harbour-fishedin.png";
const APP_INTERFACE: &str = "fr.solodki.fishedin";
const NORMALIZED: &str = "application/vnd.linkedin.normalized+json+2.1";

struct Session {
    cookies: Vec<(String, String)>,
    user_agent: String,
    me: String,
    li_at: String,
}

impl Session {
    fn csrf(&self) -> String {
        self.cookies
            .iter()
            .find(|(name, _)| name == "JSESSIONID")
            .map(|(_, value)| value.trim_matches('"').to_string())
            .unwrap_or_default()
    }

    fn profile_urn(&self) -> String {
        format!("urn:li:fsd_profile:{}", self.me)
    }
}

/// Why a connection to the stream ended.
enum Ended {
    /// LinkedIn refused the session: wait for a new one.
    Refused,
    /// The saved session is no longer the one in use.
    SessionChanged,
    /// Network trouble or a closed stream: connect again.
    Lost(String),
}

fn home() -> PathBuf {
    PathBuf::from(std::env::var("HOME").unwrap_or_else(|_| "/home/defaultuser".into()))
}

fn session_file() -> PathBuf {
    home().join(".local/share/fr.solodki/harbour-fishedin/session.json")
}

/// Folder of the application's Python client, which holds the two maps of
/// realtime topics.
fn app_dir() -> PathBuf {
    PathBuf::from(
        std::env::var("FISHEDIN_APP_DIR")
            .unwrap_or_else(|_| "/usr/share/harbour-fishedin/python".into()),
    )
}

/// Whether the user wants notifications while the application is closed:
/// the switch of the application's settings, kept in its state file. On
/// unless that file says otherwise.
fn enabled() -> bool {
    let path = home().join(".local/share/fr.solodki/harbour-fishedin/state.json");
    fs::read_to_string(path)
        .ok()
        .and_then(|text| serde_json::from_str::<Value>(&text).ok())
        .and_then(|state| state.get("background").and_then(Value::as_bool))
        .unwrap_or(true)
}

/// The saved session, or nothing when there is none or when the user has
/// switched the service off: both leave the service idle, and both end a
/// connection in progress (see heartbeats).
fn load_session() -> Option<Session> {
    if !enabled() {
        return None;
    }
    let data: Value = serde_json::from_str(&fs::read_to_string(session_file()).ok()?).ok()?;
    let cookies: Vec<(String, String)> = data
        .get("cookies")?
        .as_object()?
        .iter()
        .filter_map(|(name, value)| Some((name.clone(), value.as_str()?.to_string())))
        .collect();
    let li_at = cookies.iter().find(|(name, _)| name == "li_at")?.1.clone();
    let me = data.pointer("/me/id")?.as_str()?.to_string();
    if li_at.is_empty() || me.is_empty() {
        return None;
    }
    Some(Session {
        cookies,
        user_agent: data.get("user_agent")?.as_str()?.to_string(),
        me,
        li_at,
    })
}

fn random_bytes(count: usize) -> Vec<u8> {
    let mut bytes = vec![0u8; count];
    if let Ok(mut file) = fs::File::open("/dev/urandom") {
        let _ = file.read_exact(&mut bytes);
    }
    bytes
}

fn random_uuid() -> String {
    let mut b = random_bytes(16);
    b[6] = (b[6] & 0x0f) | 0x40;
    b[8] = (b[8] & 0x3f) | 0x80;
    let hex: Vec<String> = b.iter().map(|byte| format!("{:02x}", byte)).collect();
    format!(
        "{}-{}-{}-{}-{}",
        hex[0..4].concat(),
        hex[4..6].concat(),
        hex[6..8].concat(),
        hex[8..10].concat(),
        hex[10..16].concat()
    )
}

fn random_token(length: usize) -> String {
    const ALPHABET: &[u8] = b"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789";
    random_bytes(length)
        .iter()
        .map(|byte| ALPHABET[*byte as usize % ALPHABET.len()] as char)
        .collect()
}

/// One of the application's JSON maps, on a single line for a header.
fn compact_map(name: &str) -> Result<String, String> {
    let path = app_dir().join(name);
    let text = fs::read_to_string(&path).map_err(|e| format!("{}: {}", path.display(), e))?;
    let value: Value = serde_json::from_str(&text).map_err(|e| format!("{}: {}", name, e))?;
    Ok(value.to_string())
}

fn headers(session: &Session, accept: &str, realtime_session: &str) -> Vec<(String, String)> {
    let track = json!({
        "clientVersion": SERVICE_VERSION, "mpVersion": SERVICE_VERSION, "osName": "web",
        "timezoneOffset": 1, "timezone": "Europe/Paris", "deviceFormFactor": "DESKTOP",
        "mpName": "voyager-web", "displayDensity": 2, "displayWidth": 2880, "displayHeight": 1800
    });
    let cookie = session
        .cookies
        .iter()
        .map(|(name, value)| format!("{}={}", name, value))
        .collect::<Vec<_>>()
        .join("; ");
    vec![
        ("User-Agent".into(), session.user_agent.clone()),
        ("Accept".into(), accept.into()),
        ("Accept-Language".into(), "fr-FR,fr;q=0.9,en;q=0.8".into()),
        ("Cookie".into(), cookie),
        ("csrf-token".into(), session.csrf()),
        ("x-li-lang".into(), "fr_FR".into()),
        ("x-li-track".into(), track.to_string()),
        (
            "x-li-page-instance".into(),
            format!("urn:li:page:d_flagship3_messaging;{}==", random_token(22)),
        ),
        ("x-restli-protocol-version".into(), "2.0.0".into()),
        ("x-li-realtime-session".into(), realtime_session.into()),
        ("Referer".into(), format!("{}/messaging/", BASE)),
    ]
}

fn agent() -> ureq::Agent {
    ureq::AgentBuilder::new()
        .redirects(0)
        .timeout_connect(Duration::from_secs(30))
        .timeout_read(Duration::from_secs(150))
        .build()
}

/// Sleeps for `seconds`, waking up early when `stop` is set.
fn nap(seconds: u64, stop: &AtomicBool) {
    let until = Instant::now() + Duration::from_secs(seconds);
    while Instant::now() < until && !stop.load(Ordering::Relaxed) {
        thread::sleep(Duration::from_millis(500));
    }
}

/// Tells LinkedIn every minute that the client is alive, and notices when
/// the saved session is replaced or removed.
fn heartbeats(session: &Session, realtime_session: &str, stop: &AtomicBool, changed: &AtomicBool) {
    let agent = agent();
    let url = format!(
        "{}/realtime/realtimeFrontendClientConnectivityTracking?action=sendHeartbeat",
        BASE
    );
    let mut first = true;
    while !stop.load(Ordering::Relaxed) {
        let body = json!({
            "isFirstHeartbeat": first, "isLastHeartbeat": false,
            "realtimeSessionId": realtime_session, "mpName": "voyager-web",
            "mpVersion": SERVICE_VERSION, "clientId": "voyager-web",
            "actorUrn": session.profile_urn(), "contextUrns": [session.profile_urn()]
        });
        let mut request = agent.post(&url);
        for (name, value) in headers(session, "*/*", realtime_session) {
            request = request.set(&name, &value);
        }
        let _ = request
            .set("Content-Type", "text/plain;charset=UTF-8")
            .set("Origin", BASE)
            .send_string(&body.to_string());
        first = false;
        nap(60, stop);
        match load_session() {
            Some(current) if current.li_at == session.li_at => {}
            _ => {
                changed.store(true, Ordering::Relaxed);
                return;
            }
        }
    }
}

fn text_of(value: Option<&Value>) -> String {
    match value {
        Some(Value::String(text)) => text.clone(),
        Some(Value::Object(map)) => text_of(map.get("text")),
        _ => String::new(),
    }
}

/// The phone's language, as the session gives it to its services ("fr_FR").
fn locale() -> String {
    let from_file = || {
        fs::read_to_string("/etc/locale.conf").ok().and_then(|text| {
            text.lines()
                .find_map(|line| line.trim().strip_prefix("LANG=").map(str::to_string))
        })
    };
    let raw = std::env::var("LANG").ok().filter(|v| !v.is_empty()).or_else(from_file);
    let raw = raw.unwrap_or_default();
    raw.split('.').next().unwrap_or("").trim_matches('"').to_string()
}

/// What stands for a message that only carries an attachment, in the
/// phone's language when FishedIn is translated into it.
fn attachment_text() -> &'static str {
    let locale = locale();
    let language = locale.split('_').next().unwrap_or("");
    let chinese = match locale.as_str() {
        "zh_CN" | "zh_SG" => "zh_Hans",
        "zh_TW" | "zh_MO" => "zh_Hant",
        _ => "",
    };
    [locale.as_str(), chinese, language]
        .iter()
        .filter(|wanted| !wanted.is_empty())
        .find_map(|wanted| texts::TEXTS.iter().find(|(code, _)| code == wanted))
        .map(|(_, text)| *text)
        .unwrap_or("Attachment")
}

/// (message id, sender, text) of a message someone else sent, if the event is one.
fn incoming_message(event: &Value, session: &Session) -> Option<(String, String, String)> {
    let message = event.pointer(
        "/com.linkedin.realtimefrontend.DecoratedEvent/payload/data/doDecorateMessageMessengerRealtimeDecoration/result",
    )?;
    let sender = message.get("sender")?;
    let sender_urn = sender.get("entityUrn").and_then(Value::as_str).unwrap_or("");
    if sender_urn.ends_with(&format!(":{}", session.me)) {
        return None;
    }
    if message.get("messageBodyRenderFormat").and_then(Value::as_str) == Some("SYSTEM") {
        return None;
    }
    let kind = sender.get("participantType");
    let member = kind.and_then(|k| k.get("member")).filter(|m| !m.is_null());
    let mut name = match member {
        Some(member) => format!(
            "{} {}",
            text_of(member.get("firstName")),
            text_of(member.get("lastName"))
        ),
        None => ["organization", "custom", "agent"]
            .iter()
            .filter_map(|key| kind.and_then(|k| k.get(*key)).filter(|v| !v.is_null()))
            .map(|other| text_of(other.get("name")))
            .next()
            .unwrap_or_default(),
    }
    .trim()
    .to_string();
    if name.is_empty() {
        name = "LinkedIn".into();
    }
    let mut text = text_of(message.get("body"));
    if text.is_empty() {
        text = text_of(message.get("renderContentFallbackText"));
    }
    if text.is_empty() {
        text = attachment_text().into();
    }
    let id = message.get("entityUrn").and_then(Value::as_str).unwrap_or("").to_string();
    Some((id, name, text))
}

fn app_running(bus: &Connection) -> bool {
    bus.call_method(
        Some("org.freedesktop.DBus"),
        "/org/freedesktop/DBus",
        Some("org.freedesktop.DBus"),
        "NameHasOwner",
        &(APP_BUS_NAME,),
    )
    .ok()
    .and_then(|reply| reply.body().deserialize::<bool>().ok())
    .unwrap_or(false)
}

/// Shows the notification; tapping it starts the application.
fn notify(bus: &Connection, sender: &str, text: &str) {
    let action = format!("{} / {} activate", APP_BUS_NAME, APP_INTERFACE);
    let mut hints: HashMap<&str, DValue> = HashMap::new();
    hints.insert("category", DValue::from("x-nemo.messaging.im"));
    hints.insert("x-nemo-preview-summary", DValue::from(sender));
    hints.insert("x-nemo-preview-body", DValue::from(text));
    hints.insert("x-nemo-remote-action-default", DValue::from(action.as_str()));
    let actions: Vec<&str> = vec!["default", ""];
    let result = bus.call_method(
        Some("org.freedesktop.Notifications"),
        "/org/freedesktop/Notifications",
        Some("org.freedesktop.Notifications"),
        "Notify",
        &("FishedIn", 0u32, APP_ICON, sender, text, actions, hints, -1i32),
    );
    if let Err(error) = result {
        eprintln!("notification not shown: {}", error);
    }
}

/// One connection to the stream, read until it ends.
fn listen(session: &Session, bus: &Connection, seen: &mut VecDeque<String>) -> Ended {
    let (query_map, recipe_map) = match (
        compact_map("realtime-query-map.json"),
        compact_map("realtime-recipe-map.json"),
    ) {
        (Ok(query), Ok(recipe)) => (query, recipe),
        (Err(error), _) | (_, Err(error)) => return Ended::Lost(error),
    };
    let realtime_session = random_uuid();
    let mut request = agent().get(&format!("{}/realtime/connect?rc=1", BASE));
    for (name, value) in headers(session, "text/event-stream", &realtime_session) {
        request = request.set(&name, &value);
    }
    let response = request
        .set("x-li-accept", NORMALIZED)
        .set("x-li-query-accept", "application/graphql")
        .set("x-li-query-map", &query_map)
        .set("x-li-recipe-accept", NORMALIZED)
        .set("x-li-recipe-map", &recipe_map)
        .call();
    let response = match response {
        Ok(response) if response.status() == 200 => response,
        Ok(response) if response.status() == 401 || (300..400).contains(&response.status()) => {
            return Ended::Refused
        }
        Ok(response) => return Ended::Lost(format!("HTTP {}", response.status())),
        Err(ureq::Error::Status(401, _)) => return Ended::Refused,
        Err(ureq::Error::Status(code, _)) => return Ended::Lost(format!("HTTP {}", code)),
        Err(error) => return Ended::Lost(error.to_string()),
    };

    let stop = Arc::new(AtomicBool::new(false));
    let changed = Arc::new(AtomicBool::new(false));
    let beat = {
        let (stop, changed, realtime_session) = (stop.clone(), changed.clone(), realtime_session.clone());
        let copy = Session {
            cookies: session.cookies.clone(),
            user_agent: session.user_agent.clone(),
            me: session.me.clone(),
            li_at: session.li_at.clone(),
        };
        thread::spawn(move || heartbeats(&copy, &realtime_session, &stop, &changed))
    };

    let mut reader = BufReader::new(response.into_reader());
    let mut recent: VecDeque<(String, Instant)> = VecDeque::new();
    let mut line = Vec::new();
    let ended = loop {
        line.clear();
        match reader.read_until(b'\n', &mut line) {
            Ok(0) => break Ended::Lost("stream closed".into()),
            Err(error) => break Ended::Lost(error.to_string()),
            Ok(_) => {}
        }
        if changed.load(Ordering::Relaxed) {
            break Ended::SessionChanged;
        }
        if !line.starts_with(b"data:") {
            continue;
        }
        let event: Value = match serde_json::from_slice(&line[5..]) {
            Ok(event) => event,
            Err(_) => continue,
        };
        if event.get("com.linkedin.realtimefrontend.ClientConnection").is_some() {
            eprintln!("connected to LinkedIn");
            continue;
        }
        if let Some((id, sender, text)) = incoming_message(&event, session) {
            // The same message can arrive on two topics, and again as
            // long as it is unread: it is announced once. By its id, and
            // by sender and text for five minutes in case the id of a
            // repeat differs.
            let words = format!("{}\n{}", sender, text);
            let repeat = seen.contains(&id)
                || recent
                    .iter()
                    .any(|(w, at)| *w == words && at.elapsed() < Duration::from_secs(300));
            if repeat {
                continue;
            }
            recent.push_back((words, Instant::now()));
            if recent.len() > 50 {
                recent.pop_front();
            }
            seen.push_back(id);
            if seen.len() > 100 {
                seen.pop_front();
            }
            // The application, when it runs, shows its own notification.
            if !app_running(bus) {
                notify(bus, &sender, &text);
            }
        }
    };
    stop.store(true, Ordering::Relaxed);
    let _ = beat.join();
    if changed.load(Ordering::Relaxed) {
        return Ended::SessionChanged;
    }
    ended
}

fn main() {
    let bus = match Connection::session() {
        Ok(bus) => bus,
        Err(error) => {
            eprintln!("no session bus: {}", error);
            std::process::exit(1);
        }
    };
    // Shows a sample notification and exits: checks the path to the screen
    // without waiting for a real message.
    if std::env::args().any(|argument| argument == "--test-notification") {
        notify(&bus, "FishedIn", "Test notification of the service");
        return;
    }
    let never = AtomicBool::new(false);
    let mut seen: VecDeque<String> = VecDeque::new();
    let mut refused = String::new(); // li_at of the session LinkedIn refused
    let mut backoff = 2u64;
    eprintln!("fishedin-service {} started", env!("CARGO_PKG_VERSION"));
    loop {
        let session = match load_session() {
            Some(session) if session.li_at != refused => session,
            _ => {
                // Not logged in, or the saved session is the refused one.
                nap(30, &never);
                continue;
            }
        };
        let started = Instant::now();
        match listen(&session, &bus, &mut seen) {
            Ended::Refused => {
                eprintln!("session refused by LinkedIn: waiting for a new login");
                refused = session.li_at.clone();
            }
            Ended::SessionChanged => {
                eprintln!("session changed");
                backoff = 2;
            }
            Ended::Lost(reason) => {
                eprintln!("disconnected: {}", reason);
                if started.elapsed() > Duration::from_secs(60) {
                    backoff = 2;
                }
                nap(backoff, &never);
                backoff = (backoff * 2).min(300);
            }
        }
    }
}
