const regionCenters = {
  All: { center: [12.8797, 121.774], zoom: 6 },
  Luzon: { center: [16.2, 121.05], zoom: 7 },
  Visayas: { center: [10.45, 123.84], zoom: 7 },
  Mindanao: { center: [7.35, 125.1], zoom: 7 }
};

let map;
let knownLocationLayer;
let visitPinLayer;
let tempMarker = null;
let userMarker = null;
let selectedRating = 0;
let visitsChart;
let ratingsChart;
let selectedPhotoFiles = [];

let appState = {
  session: { authenticated: false, user: null },
  locations: [],
  visits: [],
  feedback: [],
  comments: [],
  photos: [],
  recommendations: [],
  analytics: null,
  currentCoords: null
};

async function fetchJson(url, options = {}) {
  const headers = { ...(options.headers || {}) };
  if (accessToken) {
    headers["Authorization"] = `Bearer ${accessToken}`;
  }
  const response = await fetch(url, { ...options, headers });
  if (!response.ok) {
    const payload = await response.json().catch(() => ({}));
    throw new Error(payload.error || "Request failed.");
  }
  return response.json();
}

function formatDate(dateString) {
  return new Intl.DateTimeFormat("en-PH", {
    month: "short",
    day: "numeric",
    year: "numeric",
    hour: "numeric",
    minute: "2-digit"
  }).format(new Date(dateString));
}

function getActiveRegion() {
  return document.getElementById("regionFilter").value;
}

function getCurrentDestination() {
  const destinationId = Number(document.getElementById("directionsLocation").value);
  return appState.locations.find((location) => location.id === destinationId) || appState.locations[0] || null;
}

function toNumber(value, fallback = 0) {
  const number = Number(value);
  return Number.isFinite(number) ? number : fallback;
}

function normalizeAnalytics(analytics) {
  const totals = analytics?.totals || {};

  return {
    totals: {
      locations: toNumber(totals.locations ?? analytics?.totalLocations),
      pins: toNumber(totals.pins ?? analytics?.totalPins),
      photos: toNumber(totals.photos ?? analytics?.totalPhotos),
      users: toNumber(totals.users ?? analytics?.totalUsers),
      averageRating: toNumber(totals.averageRating ?? analytics?.averageRating)
    },
    visitsByRegion: analytics?.visitsByRegion || { Luzon: 0, Visayas: 0, Mindanao: 0 },
    ratingsBreakdown: analytics?.ratingsBreakdown || { 1: 0, 2: 0, 3: 0, 4: 0, 5: 0 }
  };
}

function getFileKey(file) {
  return `${file.name}-${file.size}-${file.lastModified}`;
}

function renderSelectedPhotoFiles() {
  const selectedFilesText = document.getElementById("selectedPhotoFiles");
  const submitButton = document.getElementById("photoSubmitButton");
  if (!selectedFilesText || !submitButton) {
    return;
  }

  if (!selectedPhotoFiles.length) {
    selectedFilesText.textContent = "No photos selected yet.";
    submitButton.textContent = "Upload Tourist Photos";
    return;
  }

  const previewNames = selectedPhotoFiles.slice(0, 3).map((file) => file.name).join(", ");
  const extraCount = selectedPhotoFiles.length > 3 ? `, +${selectedPhotoFiles.length - 3} more` : "";
  selectedFilesText.textContent = `${selectedPhotoFiles.length} selected: ${previewNames}${extraCount}`;
  submitButton.textContent =
    selectedPhotoFiles.length === 1 ? "Upload Tourist Photo" : `Upload ${selectedPhotoFiles.length} Tourist Photos`;
}

function handlePhotoFileChange(event) {
  const incomingFiles = [...event.target.files];
  const knownFiles = new Set(selectedPhotoFiles.map(getFileKey));

  incomingFiles.forEach((file) => {
    const key = getFileKey(file);
    if (!knownFiles.has(key)) {
      selectedPhotoFiles.push(file);
      knownFiles.add(key);
    }
  });

  event.target.value = "";
  renderSelectedPhotoFiles();
}

function createStarButtons() {
  const starRow = document.getElementById("starRow");
  starRow.innerHTML = "";

  for (let value = 1; value <= 5; value += 1) {
    const button = document.createElement("button");
    button.type = "button";
    button.className = "star-button";
    button.textContent = "★";
    button.setAttribute("aria-label", `Rate ${value} star`);
    button.addEventListener("click", () => setRating(value));
    starRow.appendChild(button);
  }
}

function setRating(value) {
  selectedRating = value;
  const buttons = [...document.querySelectorAll(".star-button")];
  buttons.forEach((button, index) => {
    button.classList.toggle("active", index < value);
  });
  document.getElementById("selectedRatingText").textContent = `Selected rating: ${value} star${value > 1 ? "s" : ""}`;
}

function populateLocationSelects() {
  const selectIds = ["locationSelect", "feedbackLocation", "photoLocation", "directionsLocation"];

  for (const selectId of selectIds) {
    const select = document.getElementById(selectId);
    const previousValue = select.value;
    select.innerHTML = '<option value="">Select a destination</option>';

    appState.locations.forEach((location) => {
      const option = document.createElement("option");
      option.value = String(location.id);
      option.textContent = `${location.name} • ${location.province}`;
      select.appendChild(option);
    });

    if (previousValue && [...select.options].some((option) => option.value === previousValue)) {
      select.value = previousValue;
    } else if (appState.locations[0]) {
      select.value = String(appState.locations[0].id);
    }
  }
}

function updateStats() {
  if (!appState.analytics) {
    return;
  }

  const totals = appState.analytics.totals;
  document.getElementById("totalLocations").textContent = totals.locations;
  document.getElementById("totalPins").textContent = totals.pins;
  document.getElementById("averageRating").textContent = totals.averageRating.toFixed(1);
  document.getElementById("totalPhotos").textContent = totals.photos;
  document.getElementById("totalUsers").textContent = totals.users;
}

function renderSession() {
  const authenticated = appState.session?.authenticated;
  const user = appState.session?.user;
  const sessionBadge = document.getElementById("sessionBadge");
  const sessionText = document.getElementById("sessionText");
  const logoutButton = document.getElementById("logoutButton");
  const authName = document.getElementById("authName");
  const authEmail = document.getElementById("authEmail");
  const authPassword = document.getElementById("authPassword");
  const authButtons = [document.getElementById("manualLoginButton"), document.getElementById("manualRegisterButton")];

  if (authenticated && user) {
    sessionBadge.textContent = `${user.initials} • Manual`;
    sessionText.textContent = `Signed in as ${user.displayName}. Your pins, feedback, comments, and uploads will post under this account.`;
    logoutButton.classList.remove("hidden");
    authName.classList.add("hidden");
    authEmail.classList.add("hidden");
    authPassword.classList.add("hidden");
    authName.previousElementSibling.classList.add("hidden");
    authEmail.previousElementSibling.classList.add("hidden");
    authPassword.previousElementSibling.classList.add("hidden");
    authButtons.forEach((button) => button.classList.add("hidden"));
  } else {
    sessionBadge.textContent = "Guest Mode";
    sessionText.textContent = "Browse freely, then sign in to post pins, feedback, comments, and photos.";
    logoutButton.classList.add("hidden");
    authName.classList.remove("hidden");
    authEmail.classList.remove("hidden");
    authPassword.classList.remove("hidden");
    authName.previousElementSibling.classList.remove("hidden");
    authEmail.previousElementSibling.classList.remove("hidden");
    authPassword.previousElementSibling.classList.remove("hidden");
    authButtons.forEach((button) => button.classList.remove("hidden"));
  }
}

function updateAuthLocks() {
  const authenticated = Boolean(appState.session?.authenticated);
  const lockMessage = authenticated
    ? `Posting as ${appState.session.user.displayName}`
    : "Log in with email to post.";

  const targets = [
    ["visitSubmitButton", "visitLockNote"],
    ["feedbackSubmitButton", "feedbackLockNote"],
    ["commentSubmitButton", "commentLockNote"],
    ["photoSubmitButton", "photoLockNote"]
  ];

  targets.forEach(([buttonId, noteId]) => {
    const button = document.getElementById(buttonId);
    const note = document.getElementById(noteId);
    button.disabled = !authenticated;
    note.textContent = lockMessage;
  });
}

function renderRecommendationPreview() {
  const container = document.getElementById("recommendationPreview");
  container.innerHTML = "";

  appState.recommendations.slice(0, 3).forEach((item, index) => {
    const card = document.createElement("article");
    card.className = "mini-item";
    card.innerHTML = `
      <strong>${index + 1}. ${item.name}</strong>
      <p class="recommendation-meta">${item.region} • ${item.visitCount} pins • ${item.averageRating || 0}★</p>
    `;
    container.appendChild(card);
  });
}

function renderRecommendations() {
  const list = document.getElementById("recommendationList");
  list.innerHTML = "";

  appState.recommendations.forEach((item, index) => {
    const card = document.createElement("article");
    card.className = "recommendation-card";
    card.innerHTML = `
      <strong>#${index + 1} ${item.name}</strong>
      <p class="recommendation-meta">${item.city}, ${item.province} • ${item.region}</p>
      <p>${item.description}</p>
      <p class="recommendation-meta">Score ${item.score} • ${item.visitCount} user pins • ${item.averageRating || 0}★ average rating</p>
      <div class="tag-row">${item.tags.map((tag) => `<span class="tag-pill">${tag}</span>`).join("")}</div>
    `;
    list.appendChild(card);
  });
}

function renderComments() {
  const list = document.getElementById("commentList");
  list.innerHTML = "";

  appState.comments.forEach((item) => {
    const providerTag = item.provider
      ? `<span class="tag-pill">Manual</span>`
      : "";
    const card = document.createElement("article");
    card.className = "comment-card";
    card.innerHTML = `
      <strong>${item.name}</strong>
      <div class="tag-row">${providerTag}</div>
      <p>${item.comment}</p>
      <p class="comment-meta">${formatDate(item.createdAt)}</p>
    `;
    list.appendChild(card);
  });
}

function renderFeedbackFeed() {
  let container = document.getElementById("feedbackFeed");
  if (!container) {
    container = document.createElement("div");
    container.id = "feedbackFeed";
    container.className = "feed-list";
    document.getElementById("feedbackForm").insertAdjacentElement("afterend", container);
  }

  container.innerHTML = "";

  appState.feedback.slice(0, 6).forEach((item) => {
    const card = document.createElement("article");
    card.className = "feedback-card";
    card.innerHTML = `
      <strong>${item.name}</strong>
      <p class="feedback-meta">${item.locationName} • ${item.rating}★</p>
      <p>${item.message}</p>
      <p class="feedback-meta">${formatDate(item.createdAt)}</p>
    `;
    container.appendChild(card);
  });
}

function renderPhotos() {
  const gallery = document.getElementById("photoGallery");
  gallery.innerHTML = "";

  if (!appState.photos.length) {
    gallery.innerHTML = '<article class="photo-card empty-card"><p>No uploads yet. Be the first traveler to share a photo.</p></article>';
    return;
  }

  appState.photos.forEach((photo) => {
    const card = document.createElement("article");
    card.className = "photo-card";
    card.innerHTML = `
      <img class="photo-image" src="${photo.url}" alt="${photo.locationName}" />
      <div class="photo-copy">
        <strong>${photo.locationName}</strong>
        <p>${photo.caption || "Traveler shared a new moment from this destination."}</p>
        <p class="feedback-meta">${photo.uploaderName} • ${formatDate(photo.createdAt)}</p>
      </div>
    `;
    gallery.appendChild(card);
  });
}

function initializeMap() {
  map = L.map("map", {
    zoomControl: true
  }).setView(regionCenters.All.center, regionCenters.All.zoom);

  L.tileLayer("https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png", {
    attribution: "&copy; OpenStreetMap contributors"
  }).addTo(map);

  knownLocationLayer = L.layerGroup().addTo(map);
  visitPinLayer = L.layerGroup().addTo(map);

  map.on("click", (event) => {
    setSelectedCoordinates(event.latlng.lat, event.latlng.lng, "Click saved. Complete the form to pin this visit.");
  });
}

function setSelectedCoordinates(latitude, longitude, message) {
  document.getElementById("latitude").value = latitude.toFixed(6);
  document.getElementById("longitude").value = longitude.toFixed(6);
  document.getElementById("visitStatus").textContent = message || "";

  if (tempMarker) {
    tempMarker.remove();
  }

  tempMarker = L.marker([latitude, longitude], {
    opacity: 0.9
  })
    .addTo(map)
    .bindPopup("Pending visit pin")
    .openPopup();
}

function buildDirectionsUrl(location, mode) {
  const destination = `${location.latitude},${location.longitude}`;
  const params = new URLSearchParams({
    api: "1",
    destination,
    travelmode: mode
  });

  if (appState.currentCoords) {
    params.set("origin", `${appState.currentCoords.latitude},${appState.currentCoords.longitude}`);
  }

  return `https://www.google.com/maps/dir/?${params.toString()}`;
}

function renderMap() {
  knownLocationLayer.clearLayers();
  visitPinLayer.clearLayers();

  const activeRegion = getActiveRegion();
  const visibleLocations =
    activeRegion === "All"
      ? appState.locations
      : appState.locations.filter((location) => location.region === activeRegion);

  visibleLocations.forEach((location) => {
    const routeUrl = buildDirectionsUrl(location, document.getElementById("travelMode").value);

    L.circleMarker([location.latitude, location.longitude], {
      radius: 9,
      weight: 2,
      color: "#0d5b67",
      fillColor: "#ffb15c",
      fillOpacity: 0.92
    })
      .bindPopup(
        `<strong>${location.name}</strong><br>${location.city}, ${location.province}<br>${location.region}<br>${location.description}<br><a href="${routeUrl}" target="_blank" rel="noreferrer">Open directions</a>`
      )
      .addTo(knownLocationLayer);
  });

  appState.visits
    .filter((visit) => {
      if (activeRegion === "All") {
        return true;
      }
      const location = appState.locations.find((item) => item.id === visit.locationId);
      return location ? location.region === activeRegion : true;
    })
    .forEach((visit) => {
      const location = appState.locations.find((item) => item.id === visit.locationId);
      const label = location?.name || visit.customPlaceName || "Traveler pin";

      L.marker([visit.latitude, visit.longitude])
        .bindPopup(
          `<strong>${label}</strong><br>${visit.visitorName}<br>${visit.note || "Traveler added a visited pin."}`
        )
        .addTo(visitPinLayer);
    });
}

function updateRegionView() {
  const region = getActiveRegion();
  const config = regionCenters[region] || regionCenters.All;
  map.setView(config.center, config.zoom);
  renderMap();
}

function updateNearestCard(nearest) {
  document.getElementById("nearestName").textContent = nearest.name;
  document.getElementById("nearestMeta").textContent = `${nearest.city}, ${nearest.province} • ${nearest.distanceKm} km away`;
  document.getElementById("locationSelect").value = String(nearest.id);
  document.getElementById("feedbackLocation").value = String(nearest.id);
  document.getElementById("photoLocation").value = String(nearest.id);
  document.getElementById("directionsLocation").value = String(nearest.id);
}

async function useGeolocation({ saveAsSelected = false } = {}) {
  // Geolocation requires a secure context (HTTPS or localhost)
  if (window.location.protocol !== 'https:' && window.location.hostname !== 'localhost' && window.location.hostname !== '127.0.0.1') {
    document.getElementById("nearestMeta").textContent = "Location access requires HTTPS. Please access this site via a secure connection.";
    return;
  }

  if (!navigator.geolocation) {
    document.getElementById("nearestMeta").textContent = "Geolocation is not supported in this browser.";
    return;
  }

  navigator.geolocation.getCurrentPosition(
    async (position) => {
      const latitude = position.coords.latitude;
      const longitude = position.coords.longitude;
      appState.currentCoords = { latitude, longitude };

      if (userMarker) {
        userMarker.remove();
      }

      userMarker = L.marker([latitude, longitude])
        .addTo(map)
        .bindPopup("You are here")
        .openPopup();

      map.setView([latitude, longitude], 11);

      if (saveAsSelected) {
        setSelectedCoordinates(latitude, longitude, "Current location loaded into the visit form.");
      }

      try {
        const nearest = await fetchJson(`/api/nearest?lat=${latitude}&lng=${longitude}`);
        updateNearestCard(nearest);
      } catch (error) {
        document.getElementById("nearestMeta").textContent = error.message;
      }
    },
    (error) => {
      document.getElementById("nearestMeta").textContent = `Location access was blocked: ${error.message}`;
    },
    {
      enableHighAccuracy: true,
      timeout: 10000
    }
  );
}

function renderCharts() {
  if (!appState.analytics) {
    return;
  }

  const visitLabels = Object.keys(appState.analytics.visitsByRegion);
  const visitValues = Object.values(appState.analytics.visitsByRegion);
  const ratingLabels = Object.keys(appState.analytics.ratingsBreakdown).map((item) => `${item}★`);
  const ratingValues = Object.values(appState.analytics.ratingsBreakdown);

  if (visitsChart) {
    visitsChart.destroy();
  }
  if (ratingsChart) {
    ratingsChart.destroy();
  }

  visitsChart = new Chart(document.getElementById("visitsChart"), {
    type: "bar",
    data: {
      labels: visitLabels,
      datasets: [
        {
          label: "User Pins by Region",
          data: visitValues,
          backgroundColor: ["#0a7b83", "#ffb15c", "#d96851"]
        }
      ]
    },
    options: {
      responsive: true,
      plugins: {
        legend: { display: false }
      }
    }
  });

  ratingsChart = new Chart(document.getElementById("ratingsChart"), {
    type: "doughnut",
    data: {
      labels: ratingLabels,
      datasets: [
        {
          label: "Ratings",
          data: ratingValues,
          backgroundColor: ["#d96851", "#e88d62", "#f3bf67", "#8ec8c1", "#0a7b83"]
        }
      ]
    },
    options: {
      responsive: true
    }
  });
}

async function loadSession() {
  appState.session = await fetchJson("/api/session");
  renderSession();
  updateAuthLocks();
}

async function loadData() {
  const [locations, visits, feedback, comments, photos, recommendations, analytics] = await Promise.all([
    fetchJson("/api/locations"),
    fetchJson("/api/visits"),
    fetchJson("/api/feedback"),
    fetchJson("/api/comments"),
    fetchJson("/api/photos"),
    fetchJson("/api/recommendations"),
    fetchJson("/api/analytics")
  ]);

  appState = {
    ...appState,
    locations,
    visits,
    feedback,
    comments,
    photos,
    recommendations,
    analytics: normalizeAnalytics(analytics)
  };

  populateLocationSelects();
  updateStats();
  renderRecommendationPreview();
  renderRecommendations();
  renderComments();
  renderFeedbackFeed();
  renderPhotos();
  renderMap();
  renderCharts();
}

let accessToken = null;

function setAuthenticatedSession(result, status) {
  if (result.accessToken) {
    accessToken = result.accessToken;
    localStorage.setItem("accessToken", accessToken);
  } else {
    localStorage.removeItem("accessToken");
    accessToken = null;
  }

  appState.session = {
    authenticated: Boolean(result.authenticated),
    user: result.user || null
  };
  status.textContent = "Signed in successfully.";
  renderSession();
  updateAuthLocks();
}

async function handleManualLogin() {
  const status = document.getElementById("authStatus");
  const email = document.getElementById("authEmail").value.trim();
  const password = document.getElementById("authPassword").value;

  if (!email || !email.includes("@") || !password) {
    status.textContent = "Enter your email and password.";
    document.getElementById("authEmail").focus();
    return;
  }

  status.textContent = "Signing in...";

  try {
    const result = await fetchJson("/api/auth/login-manual", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ email, password })
    });
    setAuthenticatedSession(result, status);
    await loadData();
  } catch (error) {
    status.textContent = error.message;
  }
}

async function handleManualRegister() {
  const status = document.getElementById("authStatus");
  const displayName = document.getElementById("authName").value.trim();
  const email = document.getElementById("authEmail").value.trim();
  const password = document.getElementById("authPassword").value;

  if (!displayName || !email.includes("@") || password.length < 6) {
    status.textContent = "Enter your name, valid email, and a 6+ character password.";
    return;
  }

  status.textContent = "Creating account...";

  try {
    const result = await fetchJson("/api/auth/register", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ displayName, email, password })
    });
    setAuthenticatedSession(result, status);
    await loadData();
  } catch (error) {
    status.textContent = error.message;
  }
}

async function handleLogout() {
  const status = document.getElementById("authStatus");
  status.textContent = "Signing out...";

  try {
    await fetchJson("/api/auth/logout", {
      method: "POST"
    });

    accessToken = null;
    localStorage.removeItem("accessToken");
    document.getElementById("authName").value = "";
    document.getElementById("authEmail").value = "";
    document.getElementById("authPassword").value = "";
    status.textContent = "Logged out.";
    await loadSession();
  } catch (error) {
    status.textContent = error.message;
  }
}

async function handleVisitSubmit(event) {
  event.preventDefault();
  const status = document.getElementById("visitStatus");
  status.textContent = "Saving pin...";

  const latitude = Number(document.getElementById("latitude").value);
  const longitude = Number(document.getElementById("longitude").value);

  if (!Number.isFinite(latitude) || !Number.isFinite(longitude)) {
    status.textContent = "Pick a location on the map or use your current location first.";
    return;
  }

  try {
    await fetchJson("/api/visits", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        note: document.getElementById("visitNote").value,
        latitude,
        longitude,
        locationId: document.getElementById("locationSelect").value || null,
        customPlaceName: document.getElementById("customPlaceName").value
      })
    });

    event.target.reset();
    document.getElementById("latitude").value = "";
    document.getElementById("longitude").value = "";
    status.textContent = "Visit pin saved successfully.";
    if (tempMarker) {
      tempMarker.remove();
      tempMarker = null;
    }
    await loadData();
  } catch (error) {
    status.textContent = error.message;
  }
}

async function handleFeedbackSubmit(event) {
  event.preventDefault();
  const status = document.getElementById("feedbackStatus");
  status.textContent = "Submitting feedback...";

  if (!selectedRating) {
    status.textContent = "Choose a rating first.";
    return;
  }

  try {
    await fetchJson("/api/feedback", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        locationId: document.getElementById("feedbackLocation").value || null,
        rating: selectedRating,
        message: document.getElementById("feedbackMessage").value
      })
    });

    event.target.reset();
    setRating(0);
    status.textContent = "Feedback submitted.";
    await loadData();
  } catch (error) {
    status.textContent = error.message;
  }
}

async function handleCommentSubmit(event) {
  event.preventDefault();
  const status = document.getElementById("commentStatus");
  status.textContent = "Posting comment...";

  try {
    await fetchJson("/api/comments", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        comment: document.getElementById("commentMessage").value
      })
    });

    event.target.reset();
    status.textContent = "Comment posted.";
    await loadData();
  } catch (error) {
    status.textContent = error.message;
  }
}

function readFileAsDataUrl(file) {
  return new Promise((resolve, reject) => {
    const reader = new FileReader();
    reader.onload = () => resolve(reader.result);
    reader.onerror = () => reject(new Error("Unable to read the selected file."));
    reader.readAsDataURL(file);
  });
}

async function handlePhotoSubmit(event) {
  event.preventDefault();
  const status = document.getElementById("photoStatus");
  const files = [...selectedPhotoFiles];

  if (!files.length) {
    status.textContent = "Choose one or more image files first.";
    return;
  }

  status.textContent = `Uploading ${files.length} photo${files.length === 1 ? "" : "s"}...`;

  try {
    for (const [index, file] of files.entries()) {
      status.textContent = `Uploading photo ${index + 1} of ${files.length}...`;
      const imageData = await readFileAsDataUrl(file);
      await fetchJson("/api/photos", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          locationId: document.getElementById("photoLocation").value,
          caption: document.getElementById("photoCaption").value,
          imageData,
          fileName: file.name
        })
      });
    }

    event.target.reset();
    selectedPhotoFiles = [];
    renderSelectedPhotoFiles();
    status.textContent = `${files.length} photo${files.length === 1 ? "" : "s"} uploaded.`;
    await loadData();
  } catch (error) {
    status.textContent = error.message;
  }
}

function openDirections() {
  const destination = getCurrentDestination();
  if (!destination) {
    return;
  }

  const travelMode = document.getElementById("travelMode").value;
  const url = buildDirectionsUrl(destination, travelMode);
  window.open(url, "_blank", "noopener,noreferrer");
}

function registerServiceWorker() {
  if ("serviceWorker" in navigator) {
    navigator.serviceWorker.register("/service-worker.js").catch(() => {});
  }
}

function bindEvents() {
  document.getElementById("regionFilter").addEventListener("change", updateRegionView);
  document.getElementById("visitForm").addEventListener("submit", handleVisitSubmit);
  document.getElementById("feedbackForm").addEventListener("submit", handleFeedbackSubmit);
  document.getElementById("commentForm").addEventListener("submit", handleCommentSubmit);
  document.getElementById("photoFile").addEventListener("change", handlePhotoFileChange);
  document.getElementById("photoForm").addEventListener("submit", handlePhotoSubmit);
  document.getElementById("authForm").addEventListener("submit", (e) => e.preventDefault());
  document.getElementById("findMeButton").addEventListener("click", () => useGeolocation({ saveAsSelected: false }));
  document.getElementById("saveCurrentLocationButton").addEventListener("click", () =>
    useGeolocation({ saveAsSelected: true })
  );
  document.getElementById("openDirectionsButton").addEventListener("click", openDirections);
  document.getElementById("travelMode").addEventListener("change", renderMap);
  document.getElementById("logoutButton").addEventListener("click", handleLogout);
  document.getElementById("manualLoginButton").addEventListener("click", handleManualLogin);
  document.getElementById("manualRegisterButton").addEventListener("click", handleManualRegister);

  window.setInterval(() => {
    loadData().catch(() => {});
  }, 30000);
}

async function bootstrap() {
  createStarButtons();
  initializeMap();
  bindEvents();
  setRating(0);
  registerServiceWorker();

  // Restore token from localStorage
  const storedToken = localStorage.getItem("accessToken");
  if (storedToken) {
    accessToken = storedToken;
  }

  await loadSession();
  await loadData();
  useGeolocation({ saveAsSelected: false });
}

bootstrap().catch((error) => {
  const nearestMeta = document.getElementById("nearestMeta");
  if (nearestMeta) {
    nearestMeta.textContent = error.message;
  }
});
