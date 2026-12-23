const POLL_INTERVAL_STARTING_MS = 5000;
const POLL_INTERVAL_ONLINE_MS = 30000;
const TOKEN_EXPIRY_SKEW_SECONDS = 15;
const GSI_WAIT_TIMEOUT_MS = 10000;
const MAX_CONSECUTIVE_POLL_ERRORS = 2;

const STATE_LABELS = {
  offline: "Offline",
  starting: "Starting",
  online: "Online",
  failed: "Failed",
};

const STAGE_DESCRIPTIONS = {
  stopped: "The server is currently stopped to save idle compute and networking costs.",
  provisioning_pod: "Provisioning the Minecraft server pod and compute node…",
  awaiting_ip: "Allocating a temporary public IP address…",
  starting_minecraft: "Loading the world and starting Minecraft…",
  ready: "Server is online and ready for players.",
  startup_timeout: "Startup timed out before the server became ready.",
  error: "The server encountered an error during startup.",
};

const STARTUP_STEP_ORDER = ["provisioning_pod", "awaiting_ip", "starting_minecraft"];

const dom = {
  serverName: document.getElementById("server-name"),
  userBar: document.getElementById("user-bar"),
  userBadge: document.getElementById("user-badge"),
  signOutBtn: document.getElementById("sign-out-btn"),
  setupAlert: document.getElementById("setup-alert"),
  setupAlertMessage: document.getElementById("setup-alert-message"),
  authCard: document.getElementById("auth-card"),
  gsiButtonContainer: document.getElementById("gsi-button-container"),
  authMessage: document.getElementById("auth-message"),
  controlCard: document.getElementById("control-card"),
  statusPill: document.getElementById("status-pill"),
  statusLabel: document.getElementById("status-label"),
  stageText: document.getElementById("stage-text"),
  startupSteps: document.getElementById("startup-steps"),
  feedbackBanner: document.getElementById("feedback-banner"),
  feedbackMessage: document.getElementById("feedback-message"),
  addressPanel: document.getElementById("address-panel"),
  addressValue: document.getElementById("address-value"),
  copyAddressBtn: document.getElementById("copy-address-btn"),
  copyFeedback: document.getElementById("copy-feedback"),
  addressChangeNote: document.getElementById("address-change-note"),
  sessionMeta: document.getElementById("session-meta"),
  startBtn: document.getElementById("start-btn"),
  refreshBtn: document.getElementById("refresh-btn"),
  pollingIndicator: document.getElementById("polling-indicator"),
};

// Runtime state kept strictly in memory (never localStorage or sessionStorage).
const state = {
  config: null,
  idToken: null,
  userEmail: null,
  userName: null,
  tokenExp: null,
  serverState: null,
  currentAddress: null,
  previousOnlineAddress: null,
  previousOnlineSessionId: null,
  requestInFlight: false,
  startInFlight: false,
  pollTimerId: null,
  activeAbortController: null,
  requestSeq: 0,
  consecutivePollErrors: 0,
  copyResetTimerId: null,
  gsiInitialized: false,
};

function isValidApiUrl(value) {
  if (typeof value !== "string" || !value.trim() || value.includes("REPLACE")) {
    return false;
  }
  try {
    const parsed = new URL(value);
    const isHttps = parsed.protocol === "https:";
    const isLocalHttp =
      parsed.protocol === "http:" &&
      (parsed.hostname === "localhost" || parsed.hostname === "127.0.0.1");
    return isHttps || isLocalHttp;
  } catch {
    return false;
  }
}

function isValidClientId(value) {
  return (
    typeof value === "string" &&
    value.trim().length > 0 &&
    !value.includes("REPLACE") &&
    value.endsWith(".apps.googleusercontent.com")
  );
}

async function loadConfig() {
  let response;
  try {
    response = await fetch("./config.json", { cache: "no-store" });
  } catch {
    throw new Error(
      "Unable to load ./config.json. Deploy config.json alongside index.html using config.example.json as a template."
    );
  }

  if (!response.ok) {
    throw new Error(
      `Missing or unreadable ./config.json (HTTP ${response.status}). Copy config.example.json, populate apiBaseUrl and googleClientId, and upload config.json to the bucket.`
    );
  }

  let raw;
  try {
    raw = await response.json();
  } catch {
    throw new Error("./config.json is not valid JSON. Verify the deployed file format.");
  }

  if (!raw || typeof raw !== "object") {
    throw new Error("./config.json must contain a JSON object.");
  }

  if (!isValidApiUrl(raw.apiBaseUrl)) {
    throw new Error(
      "config.json has a missing or placeholder apiBaseUrl. Set it to the deployed Cloud Run HTTPS URL."
    );
  }

  if (!isValidClientId(raw.googleClientId)) {
    throw new Error(
      "config.json has a missing or placeholder googleClientId. Set it to your Google OAuth Web Client ID."
    );
  }

  return {
    apiBaseUrl: raw.apiBaseUrl.replace(/\/+$/, ""),
    googleClientId: raw.googleClientId.trim(),
    serverName:
      typeof raw.serverName === "string" && raw.serverName.trim()
        ? raw.serverName.trim()
        : "PumpkinMC",
  };
}

function decodeJwtPayload(token) {
  try {
    const parts = token.split(".");
    if (parts.length !== 3) {
      return null;
    }
    const base64 = parts[1].replace(/-/g, "+").replace(/_/g, "/");
    const padded = base64.padEnd(base64.length + ((4 - (base64.length % 4)) % 4), "=");
    const binary = atob(padded);
    const bytes = Uint8Array.from(binary, (char) => char.charCodeAt(0));
    const json = new TextDecoder().decode(bytes);
    return JSON.parse(json);
  } catch {
    return null;
  }
}

function isTokenExpired() {
  if (!state.idToken) {
    return true;
  }
  if (typeof state.tokenExp !== "number") {
    return false;
  }
  const nowSeconds = Math.floor(Date.now() / 1000);
  return nowSeconds >= state.tokenExp - TOKEN_EXPIRY_SKEW_SECONDS;
}

function showSetupError(message) {
  dom.setupAlertMessage.textContent = message;
  dom.setupAlert.hidden = false;
  dom.authCard.hidden = true;
  dom.controlCard.hidden = true;
  dom.userBar.hidden = true;
}

function showAuthMessage(message) {
  if (!message) {
    dom.authMessage.textContent = "";
    dom.authMessage.hidden = true;
    return;
  }
  dom.authMessage.textContent = message;
  dom.authMessage.hidden = false;
}

function showFeedback(message, tone = "info") {
  if (!message) {
    dom.feedbackMessage.textContent = "";
    dom.feedbackBanner.hidden = true;
    dom.feedbackBanner.className = "alert";
    return;
  }
  dom.feedbackMessage.textContent = message;
  dom.feedbackBanner.className =
    tone === "error"
      ? "alert alert-error"
      : tone === "warning"
        ? "alert alert-warning"
        : "alert";
  dom.feedbackBanner.setAttribute("role", tone === "error" ? "alert" : "status");
  dom.feedbackBanner.hidden = false;
}

function clearDisplayedAddress() {
  state.currentAddress = null;
  dom.addressValue.textContent = "";
  dom.addressPanel.hidden = true;
  dom.copyFeedback.textContent = "";
  dom.addressChangeNote.hidden = true;
  dom.copyAddressBtn.textContent = "Copy Address";
  if (state.copyResetTimerId !== null) {
    window.clearTimeout(state.copyResetTimerId);
    state.copyResetTimerId = null;
  }
}

function stopPolling() {
  if (state.pollTimerId !== null) {
    window.clearTimeout(state.pollTimerId);
    state.pollTimerId = null;
  }
  updatePollingIndicator();
}

function abortActiveRequest() {
  if (state.activeAbortController) {
    state.activeAbortController.abort();
    state.activeAbortController = null;
  }
}

function clearSession(authNotice = "") {
  stopPolling();
  abortActiveRequest();
  state.requestSeq += 1;

  state.idToken = null;
  state.userEmail = null;
  state.userName = null;
  state.tokenExp = null;
  state.serverState = null;
  state.requestInFlight = false;
  state.startInFlight = false;
  state.consecutivePollErrors = 0;

  clearDisplayedAddress();
  showFeedback("");
  dom.sessionMeta.textContent = "";
  dom.sessionMeta.hidden = true;
  dom.startupSteps.hidden = true;
  dom.stageText.textContent = "";
  dom.pollingIndicator.textContent = "";

  dom.userBadge.textContent = "";
  dom.userBar.hidden = true;
  dom.controlCard.hidden = true;
  dom.authCard.hidden = false;

  showAuthMessage(authNotice);
  updateActionButtons();
}

function updateActionButtons() {
  const signedIn = Boolean(state.idToken) && !isTokenExpired();
  const busy = state.requestInFlight || state.startInFlight;
  const serverState = state.serverState;

  dom.refreshBtn.disabled = !signedIn || busy;

  if (!signedIn) {
    dom.startBtn.disabled = true;
    dom.startBtn.textContent = "Start Server";
    return;
  }

  if (state.startInFlight) {
    dom.startBtn.disabled = true;
    dom.startBtn.textContent = "Starting…";
    return;
  }

  if (serverState === "starting") {
    dom.startBtn.disabled = true;
    dom.startBtn.textContent = "Starting…";
    return;
  }

  if (serverState === "online") {
    dom.startBtn.disabled = true;
    dom.startBtn.textContent = "Server Online";
    return;
  }

  if (serverState === "failed") {
    dom.startBtn.disabled = busy;
    dom.startBtn.textContent = "Retry Start";
    return;
  }

  dom.startBtn.disabled = busy;
  dom.startBtn.textContent = "Start Server";
}

function updatePollingIndicator() {
  if (!state.idToken) {
    dom.pollingIndicator.textContent = "";
    return;
  }
  if (document.hidden && (state.serverState === "starting" || state.serverState === "online")) {
    dom.pollingIndicator.textContent = "Auto-refresh paused while tab is hidden.";
    return;
  }
  if (state.serverState === "starting") {
    dom.pollingIndicator.textContent = "Auto-refreshing every 5 seconds while starting…";
    return;
  }
  if (state.serverState === "online") {
    dom.pollingIndicator.textContent = "Auto-refreshing every 30 seconds while online.";
    return;
  }
  dom.pollingIndicator.textContent = "Auto-refresh idle. Click Refresh Status to check again.";
}

function renderStartupSteps(stage) {
  const stepIndex = STARTUP_STEP_ORDER.indexOf(stage);
  const items = dom.startupSteps.querySelectorAll("li[data-step]");
  items.forEach((item, index) => {
    item.classList.remove("step-active", "step-done");
    if (stepIndex === -1) {
      if (index === 0) {
        item.classList.add("step-active");
      }
      return;
    }
    if (index < stepIndex) {
      item.classList.add("step-done");
    } else if (index === stepIndex) {
      item.classList.add("step-active");
    }
  });
  dom.startupSteps.hidden = false;
}

function formatStartedAt(startedAt) {
  if (typeof startedAt !== "string" || !startedAt.trim()) {
    return "";
  }
  const date = new Date(startedAt);
  if (Number.isNaN(date.getTime())) {
    return "";
  }
  return `Session started at ${date.toLocaleTimeString([], {
    hour: "2-digit",
    minute: "2-digit",
    second: "2-digit",
  })}`;
}

function extractOnlineAddress(payload) {
  if (typeof payload.address === "string" && payload.address.trim()) {
    return payload.address.trim();
  }
  if (
    typeof payload.host === "string" &&
    payload.host.trim() &&
    (typeof payload.port === "number" || typeof payload.port === "string")
  ) {
    return `${payload.host.trim()}:${payload.port}`;
  }
  return null;
}

function renderStatus(payload) {
  const normalizedState =
    typeof payload?.state === "string" && payload.state in STATE_LABELS
      ? payload.state
      : "failed";
  const stage = typeof payload?.stage === "string" ? payload.stage : "";
  const message = typeof payload?.message === "string" ? payload.message.trim() : "";

  state.serverState = normalizedState;
  state.consecutivePollErrors = 0;

  dom.statusPill.className = `status-pill status-${normalizedState}`;
  dom.statusLabel.textContent = STATE_LABELS[normalizedState];

  dom.stageText.textContent =
    STAGE_DESCRIPTIONS[stage] ||
    (normalizedState === "starting"
      ? "Starting the server…"
      : normalizedState === "online"
        ? "Server is online and ready for players."
        : normalizedState === "offline"
          ? "Server is offline."
          : "Server failed to start.");

  if (normalizedState === "starting") {
    renderStartupSteps(stage);
  } else {
    dom.startupSteps.hidden = true;
  }

  // Strictly clear any displayed address whenever state !== "online".
  if (normalizedState !== "online") {
    clearDisplayedAddress();
  } else {
    const resolvedAddress = extractOnlineAddress(payload);
    if (!resolvedAddress) {
      clearDisplayedAddress();
    } else {
      const addressChanged =
        state.previousOnlineAddress !== null &&
        state.previousOnlineAddress !== resolvedAddress;
      const sessionChanged =
        typeof payload.sessionId === "string" &&
        payload.sessionId &&
        state.previousOnlineSessionId !== null &&
        state.previousOnlineSessionId !== payload.sessionId;

      state.currentAddress = resolvedAddress;
      dom.addressValue.textContent = resolvedAddress;
      dom.addressPanel.hidden = false;
      dom.addressChangeNote.hidden = !(addressChanged || sessionChanged);

      state.previousOnlineAddress = resolvedAddress;
      if (typeof payload.sessionId === "string" && payload.sessionId) {
        state.previousOnlineSessionId = payload.sessionId;
      }
    }
  }

  if (message) {
    const tone = normalizedState === "failed" ? "error" : "info";
    showFeedback(message, tone);
  } else {
    showFeedback("");
  }

  if (normalizedState === "starting" || normalizedState === "online") {
    const metaParts = [];
    const startedText = formatStartedAt(payload?.startedAt);
    if (startedText) {
      metaParts.push(startedText);
    }
    if (typeof payload?.sessionId === "string" && payload.sessionId.trim()) {
      metaParts.push(`Session ${payload.sessionId.trim()}`);
    }
    if (metaParts.length > 0) {
      dom.sessionMeta.textContent = metaParts.join(" · ");
      dom.sessionMeta.hidden = false;
    } else {
      dom.sessionMeta.textContent = "";
      dom.sessionMeta.hidden = true;
    }
  } else {
    dom.sessionMeta.textContent = "";
    dom.sessionMeta.hidden = true;
  }

  updateActionButtons();
  scheduleNextPoll();
}

function scheduleNextPoll(overrideDelayMs = null) {
  stopPolling();

  if (!state.idToken || isTokenExpired() || document.hidden) {
    updatePollingIndicator();
    return;
  }

  let delayMs = overrideDelayMs;
  if (delayMs === null) {
    if (state.serverState === "starting") {
      delayMs = POLL_INTERVAL_STARTING_MS;
    } else if (state.serverState === "online") {
      delayMs = POLL_INTERVAL_ONLINE_MS;
    } else {
      updatePollingIndicator();
      return;
    }
  }

  updatePollingIndicator();
  state.pollTimerId = window.setTimeout(() => {
    state.pollTimerId = null;
    fetchStatus({ isBackgroundPoll: true });
  }, delayMs);
}

async function parseErrorMessage(response) {
  try {
    const data = await response.json();
    if (data && typeof data.message === "string" && data.message.trim()) {
      return data.message.trim();
    }
    if (data && typeof data.error === "string" && data.error.trim()) {
      return data.error.trim();
    }
  } catch {
    // Ignore non-JSON error bodies.
  }
  return "";
}

async function callApi(path, method) {
  if (!state.config) {
    return null;
  }
  if (!state.idToken || isTokenExpired()) {
    clearSession("Your Google sign-in expired. Please sign in again.");
    return null;
  }

  abortActiveRequest();
  const controller = new AbortController();
  state.activeAbortController = controller;
  const seq = ++state.requestSeq;

  const response = await fetch(`${state.config.apiBaseUrl}${path}`, {
    method,
    headers: {
      Authorization: `Bearer ${state.idToken}`,
      Accept: "application/json",
    },
    signal: controller.signal,
    cache: "no-store",
  });

  if (seq !== state.requestSeq) {
    return null;
  }

  return response;
}

async function handleApiResponse(response, { isStart = false, isBackgroundPoll = false } = {}) {
  if (!response) {
    return;
  }

  if (response.status === 200 || response.status === 202) {
    let payload;
    try {
      payload = await response.json();
    } catch {
      clearDisplayedAddress();
      showFeedback("Received an invalid JSON response from the management API.", "error");
      return;
    }
    renderStatus(payload);
    return;
  }

  const serverMessage = await parseErrorMessage(response);

  if (response.status === 401) {
    clearSession(
      serverMessage || "Your Google sign-in expired or was rejected. Please sign in again."
    );
    return;
  }

  if (response.status === 403) {
    clearSession(
      serverMessage ||
        "Your Google account is not authorized to access this server. Ask the operator to verify your invitation."
    );
    return;
  }

  if (response.status === 409) {
    showFeedback(
      serverMessage || "A server operation is already in progress. Refreshing status…",
      "warning"
    );
    if (isStart) {
      await fetchStatus({ isBackgroundPoll: false });
    } else {
      scheduleNextPoll(POLL_INTERVAL_STARTING_MS);
    }
    return;
  }

  if (response.status === 429) {
    const retryAfterSec = Number.parseInt(response.headers.get("Retry-After") || "", 10);
    const retryDelayMs =
      Number.isFinite(retryAfterSec) && retryAfterSec > 0
        ? Math.min(retryAfterSec * 1000, 60000)
        : 15000;
    showFeedback(
      serverMessage || "Too many requests. Waiting briefly before retrying.",
      "warning"
    );
    if (state.serverState === "starting" || state.serverState === "online") {
      scheduleNextPoll(retryDelayMs);
    }
    return;
  }

  // 5xx or unexpected status codes.
  state.consecutivePollErrors += 1;
  if (!isBackgroundPoll || state.consecutivePollErrors >= MAX_CONSECUTIVE_POLL_ERRORS) {
    clearDisplayedAddress();
  }
  showFeedback(
    serverMessage ||
      `Management API returned HTTP ${response.status}. Try Refresh Status in a moment.`,
    "error"
  );
  if (state.serverState === "starting" || state.serverState === "online") {
    scheduleNextPoll(15000);
  }
}

async function fetchStatus({ isBackgroundPoll = false } = {}) {
  if (!state.idToken || state.startInFlight) {
    return;
  }

  state.requestInFlight = true;
  if (!isBackgroundPoll) {
    updateActionButtons();
  }

  try {
    const response = await callApi("/v1/status", "GET");
    await handleApiResponse(response, { isStart: false, isBackgroundPoll });
  } catch (error) {
    if (error?.name === "AbortError") {
      return;
    }
    state.consecutivePollErrors += 1;
    if (!isBackgroundPoll || state.consecutivePollErrors >= MAX_CONSECUTIVE_POLL_ERRORS) {
      clearDisplayedAddress();
    }
    showFeedback(
      "Could not reach the management API. Check your network connection and click Refresh Status.",
      "error"
    );
    if (state.serverState === "starting" || state.serverState === "online") {
      scheduleNextPoll(15000);
    }
  } finally {
    state.requestInFlight = false;
    updateActionButtons();
  }
}

async function handleStartClick() {
  if (!state.idToken || state.startInFlight || state.requestInFlight) {
    return;
  }

  stopPolling();
  clearDisplayedAddress();
  state.startInFlight = true;
  showFeedback("Sending start request…", "info");
  updateActionButtons();

  try {
    const response = await callApi("/v1/start", "POST");
    await handleApiResponse(response, { isStart: true, isBackgroundPoll: false });
  } catch (error) {
    if (error?.name === "AbortError") {
      return;
    }
    showFeedback(
      "Failed to contact the management API to start the server. Check your connection and retry.",
      "error"
    );
  } finally {
    state.startInFlight = false;
    updateActionButtons();
  }
}

async function handleCopyAddress() {
  if (!state.currentAddress) {
    return;
  }

  const text = state.currentAddress;
  let copied = false;

  if (navigator.clipboard && typeof navigator.clipboard.writeText === "function") {
    try {
      await navigator.clipboard.writeText(text);
      copied = true;
    } catch {
      copied = false;
    }
  }

  if (!copied) {
    const helper = document.createElement("textarea");
    helper.value = text;
    helper.setAttribute("readonly", "");
    helper.className = "copy-helper";
    document.body.appendChild(helper);
    helper.focus();
    helper.select();
    try {
      copied = document.execCommand("copy");
    } catch {
      copied = false;
    }
    document.body.removeChild(helper);
  }

  if (state.copyResetTimerId !== null) {
    window.clearTimeout(state.copyResetTimerId);
  }

  if (copied) {
    dom.copyAddressBtn.textContent = "Copied!";
    dom.copyFeedback.textContent = `Copied ${text} to clipboard.`;
    state.copyResetTimerId = window.setTimeout(() => {
      dom.copyAddressBtn.textContent = "Copy Address";
      dom.copyFeedback.textContent = "";
      state.copyResetTimerId = null;
    }, 2500);
  } else {
    dom.copyFeedback.textContent =
      "Automatic copy was blocked. Select the address above and copy it manually.";
  }
}

function handleCredentialResponse(credentialResponse) {
  const token = credentialResponse?.credential;
  if (typeof token !== "string" || !token) {
    showAuthMessage("Google sign-in did not return a credential. Please try again.");
    return;
  }

  const claims = decodeJwtPayload(token);
  state.idToken = token;
  state.userEmail = typeof claims?.email === "string" ? claims.email : null;
  state.userName = typeof claims?.name === "string" ? claims.name : null;
  state.tokenExp = typeof claims?.exp === "number" ? claims.exp : null;
  state.serverState = null;
  state.consecutivePollErrors = 0;

  clearDisplayedAddress();
  showAuthMessage("");
  showFeedback("");

  dom.userBadge.textContent = state.userEmail || state.userName || "Signed in";
  dom.userBar.hidden = false;
  dom.authCard.hidden = true;
  dom.controlCard.hidden = false;

  dom.statusPill.className = "status-pill status-unknown";
  dom.statusLabel.textContent = "Checking…";
  dom.stageText.textContent = "Fetching current server status…";
  dom.startupSteps.hidden = true;

  updateActionButtons();
  fetchStatus({ isBackgroundPoll: false });
}

function handleSignOut() {
  if (window.google?.accounts?.id) {
    try {
      window.google.accounts.id.disableAutoSelect();
    } catch {
      // Ignore GSI auto-select errors.
    }
  }
  clearSession("");
}

function waitForGsi(timeoutMs) {
  return new Promise((resolve, reject) => {
    if (window.google?.accounts?.id) {
      resolve(window.google.accounts.id);
      return;
    }

    const startedAt = Date.now();
    const intervalId = window.setInterval(() => {
      if (window.google?.accounts?.id) {
        window.clearInterval(intervalId);
        resolve(window.google.accounts.id);
        return;
      }
      if (Date.now() - startedAt >= timeoutMs) {
        window.clearInterval(intervalId);
        reject(
          new Error(
            "Google Sign-In failed to load. Allow https://accounts.google.com/gsi/client and reload the page."
          )
        );
      }
    }, 100);
  });
}

async function initializeGoogleSignIn(clientId) {
  const gsi = await waitForGsi(GSI_WAIT_TIMEOUT_MS);
  if (state.gsiInitialized) {
    return;
  }

  gsi.initialize({
    client_id: clientId,
    callback: handleCredentialResponse,
    auto_select: false,
    cancel_on_tap_outside: true,
  });

  dom.gsiButtonContainer.replaceChildren();
  gsi.renderButton(dom.gsiButtonContainer, {
    theme: "outline",
    size: "large",
    type: "standard",
    text: "signin_with",
    shape: "rectangular",
  });

  state.gsiInitialized = true;
}

function handleVisibilityChange() {
  if (!state.idToken) {
    return;
  }
  if (document.hidden) {
    stopPolling();
    return;
  }
  if (state.serverState === "starting" || state.serverState === "online") {
    fetchStatus({ isBackgroundPoll: true });
  }
}

async function init() {
  dom.startBtn.addEventListener("click", handleStartClick);
  dom.refreshBtn.addEventListener("click", () => fetchStatus({ isBackgroundPoll: false }));
  dom.copyAddressBtn.addEventListener("click", handleCopyAddress);
  dom.signOutBtn.addEventListener("click", handleSignOut);
  document.addEventListener("visibilitychange", handleVisibilityChange);

  try {
    const config = await loadConfig();
    state.config = config;
    dom.serverName.textContent = config.serverName;
    document.title = `${config.serverName} Server Control`;
    await initializeGoogleSignIn(config.googleClientId);
  } catch (error) {
    showSetupError(
      error instanceof Error ? error.message : "Failed to initialize the management page."
    );
  }
}

init();
