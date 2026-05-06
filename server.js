const http = require("http");
const fs = require("fs");
const path = require("path");
const crypto = require("crypto");
const { URL } = require("url");

const PORT = process.env.PORT || 3000;
const HOST = process.env.HOST || (process.env.NODE_ENV === "production" ? "0.0.0.0" : "127.0.0.1");
const PUBLIC_DIR = path.join(__dirname, "public");
const UPLOAD_DIR = path.join(PUBLIC_DIR, "uploads");
const DATA_FILE = path.join(__dirname, "data", "db.json");

fs.mkdirSync(UPLOAD_DIR, { recursive: true });

const MIME_TYPES = {
  ".css": "text/css; charset=utf-8",
  ".html": "text/html; charset=utf-8",
  ".ico": "image/x-icon",
  ".jpeg": "image/jpeg",
  ".jpg": "image/jpeg",
  ".js": "application/javascript; charset=utf-8",
  ".json": "application/json; charset=utf-8",
  ".png": "image/png",
  ".svg": "image/svg+xml; charset=utf-8",
  ".txt": "text/plain; charset=utf-8",
  ".webp": "image/webp"
};

function ensureDataShape(rawData) {
  return {
    locations: Array.isArray(rawData.locations) ? rawData.locations : [],
    visits: Array.isArray(rawData.visits) ? rawData.visits : [],
    feedback: Array.isArray(rawData.feedback) ? rawData.feedback : [],
    comments: Array.isArray(rawData.comments) ? rawData.comments : [],
    users: Array.isArray(rawData.users) ? rawData.users : [],
    sessions: Array.isArray(rawData.sessions) ? rawData.sessions : [],
    photos: Array.isArray(rawData.photos) ? rawData.photos : []
  };
}

function readData() {
  return ensureDataShape(JSON.parse(fs.readFileSync(DATA_FILE, "utf8")));
}

function writeData(data) {
  fs.writeFileSync(DATA_FILE, `${JSON.stringify(ensureDataShape(data), null, 2)}\n`, "utf8");
}

function sendJson(res, statusCode, payload, extraHeaders = {}) {
  res.writeHead(statusCode, {
    "Content-Type": "application/json; charset=utf-8",
    "Cache-Control": "no-store",
    ...extraHeaders
  });
  res.end(JSON.stringify(payload));
}

function sendFile(res, filePath) {
  const extension = path.extname(filePath).toLowerCase();
  const contentType = MIME_TYPES[extension] || "application/octet-stream";

  fs.readFile(filePath, (error, content) => {
    if (error) {
      sendJson(res, 404, { error: "File not found." });
      return;
    }

    res.writeHead(200, { "Content-Type": contentType });
    res.end(content);
  });
}

function parseBody(req) {
  return new Promise((resolve, reject) => {
    let raw = "";

    req.on("data", (chunk) => {
      raw += chunk.toString();
      if (raw.length > 8_000_000) {
        reject(new Error("Payload too large."));
      }
    });

    req.on("end", () => {
      if (!raw) {
        resolve({});
        return;
      }

      try {
        resolve(JSON.parse(raw));
      } catch (error) {
        reject(new Error("Invalid JSON body."));
      }
    });

    req.on("error", reject);
  });
}

function sanitizeText(value, maxLength = 120) {
  return String(value || "")
    .replace(/\s+/g, " ")
    .trim()
    .slice(0, maxLength);
}

function normalizeRegion(value) {
  const allowed = new Set(["Luzon", "Visayas", "Mindanao"]);
  return allowed.has(value) ? value : "All";
}

function getNextId(items) {
  return items.reduce((max, item) => Math.max(max, Number(item.id) || 0), 0) + 1;
}

function haversineKm(lat1, lng1, lat2, lng2) {
  const toRadians = (value) => (value * Math.PI) / 180;
  const earthRadiusKm = 6371;
  const dLat = toRadians(lat2 - lat1);
  const dLng = toRadians(lng2 - lng1);
  const a =
    Math.sin(dLat / 2) * Math.sin(dLat / 2) +
    Math.cos(toRadians(lat1)) *
      Math.cos(toRadians(lat2)) *
      Math.sin(dLng / 2) *
      Math.sin(dLng / 2);

  return 2 * earthRadiusKm * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
}

function getLocationMap(locations) {
  return new Map(locations.map((location) => [location.id, location]));
}

function getUserMap(users) {
  return new Map(users.map((user) => [user.id, user]));
}

function createInitials(displayName) {
  const parts = sanitizeText(displayName, 60).split(" ").filter(Boolean).slice(0, 2);
  return (parts.map((part) => part[0]).join("") || "TG").toUpperCase();
}

function sanitizeUser(user) {
  if (!user) {
    return null;
  }

  return {
    id: user.id,
    displayName: user.displayName,
    email: user.email,
    provider: user.provider,
    initials: user.initials,
    createdAt: user.createdAt
  };
}

function parseCookies(req) {
  const header = req.headers.cookie || "";
  return header.split(";").reduce((cookies, part) => {
    const [name, ...rest] = part.trim().split("=");
    if (!name) {
      return cookies;
    }

    cookies[name] = decodeURIComponent(rest.join("="));
    return cookies;
  }, {});
}

function serializeCookie(name, value, options = {}) {
  const segments = [`${name}=${encodeURIComponent(value)}`];
  segments.push(`Path=${options.path || "/"}`);

  if (options.maxAge !== undefined) {
    segments.push(`Max-Age=${options.maxAge}`);
  }

  if (options.httpOnly !== false) {
    segments.push("HttpOnly");
  }

  segments.push(`SameSite=${options.sameSite || "Lax"}`);

  if (options.secure) {
    segments.push("Secure");
  }

  return segments.join("; ");
}

function getSessionContext(req, data) {
  const cookies = parseCookies(req);
  const authorization = req.headers.authorization || "";
  const bearerToken = authorization.toLowerCase().startsWith("bearer ")
    ? authorization.slice(7).trim()
    : "";
  const token = bearerToken || cookies.tourism_session;
  if (!token) {
    return { token: null, session: null, user: null };
  }

  const session = data.sessions.find((item) => item.token === token);
  if (!session) {
    return { token, session: null, user: null };
  }

  const user = data.users.find((item) => item.id === session.userId) || null;
  return { token, session, user };
}

function buildRecommendations(data) {
  const feedbackByLocation = new Map();
  const visitsByLocation = new Map();

  for (const item of data.feedback) {
    if (!feedbackByLocation.has(item.locationId)) {
      feedbackByLocation.set(item.locationId, []);
    }
    feedbackByLocation.get(item.locationId).push(item.rating);
  }

  for (const visit of data.visits) {
    if (!visit.locationId) {
      continue;
    }
    visitsByLocation.set(visit.locationId, (visitsByLocation.get(visit.locationId) || 0) + 1);
  }

  return data.locations
    .map((location) => {
      const ratings = feedbackByLocation.get(location.id) || [];
      const visitCount = visitsByLocation.get(location.id) || 0;
      const averageRating = ratings.length
        ? ratings.reduce((sum, value) => sum + value, 0) / ratings.length
        : 0;
      const score = visitCount * 1.4 + averageRating * 2;

      return {
        ...location,
        visitCount,
        averageRating: Number(averageRating.toFixed(1)),
        score: Number(score.toFixed(2))
      };
    })
    .sort((a, b) => b.score - a.score || b.averageRating - a.averageRating)
    .slice(0, 5);
}

function buildAnalytics(data) {
  const locationMap = getLocationMap(data.locations);
  const visitsByRegion = { Luzon: 0, Visayas: 0, Mindanao: 0 };
  const ratingsBreakdown = { 1: 0, 2: 0, 3: 0, 4: 0, 5: 0 };
  const allRatings = [];

  for (const visit of data.visits) {
    const location = locationMap.get(visit.locationId);
    const region = location ? location.region : "All";
    if (region !== "All") {
      visitsByRegion[region] += 1;
    }
  }

  for (const item of data.feedback) {
    ratingsBreakdown[item.rating] += 1;
    allRatings.push(item.rating);
  }

  const averageRating = allRatings.length
    ? allRatings.reduce((sum, rating) => sum + rating, 0) / allRatings.length
    : 0;

  return {
    totalLocations: data.locations.length,
    totalPins: data.visits.length,
    totalFeedback: data.feedback.length,
    totalComments: data.comments.length,
    totalPhotos: data.photos.length,
    totalUsers: data.users.length,
    averageRating: Number(averageRating.toFixed(1)),
    visitsByRegion,
    ratingsBreakdown
  };
}

function buildPhotoFeed(data) {
  const locationMap = getLocationMap(data.locations);
  const userMap = getUserMap(data.users);

  return data.photos
    .slice()
    .sort((a, b) => new Date(b.createdAt) - new Date(a.createdAt))
    .map((photo) => ({
      ...photo,
      locationName: locationMap.get(photo.locationId)?.name || "Pinned location",
      uploaderName: userMap.get(photo.userId)?.displayName || "Traveler"
    }));
}

function requireAuth(req, res, data) {
  const { user, token } = getSessionContext(req, data);

  if (!user || !token) {
    sendJson(res, 401, { error: "Please log in first to post or upload content." });
    return null;
  }

  return user;
}

function saveBase64Image({ imageData, fileName }) {
  const match = String(imageData || "").match(/^data:image\/(png|jpeg|jpg|webp);base64,(.+)$/);
  if (!match) {
    throw new Error("Only PNG, JPG, JPEG, and WEBP images are supported.");
  }

  const subtype = match[1] === "jpeg" ? "jpg" : match[1];
  const buffer = Buffer.from(match[2], "base64");
  if (buffer.length > 2_500_000) {
    throw new Error("Image is too large. Keep uploads under 2.5MB.");
  }

  const safeBase = sanitizeText(fileName || "tourist-photo", 80)
    .toLowerCase()
    .replace(/\.[a-z0-9]+$/i, "")
    .replace(/[^a-z0-9]+/g, "-")
    .replace(/^-+|-+$/g, "") || "tourist-photo";
  const storedName = `${Date.now()}-${crypto.randomUUID().slice(0, 8)}-${safeBase}.${subtype}`;
  const absolutePath = path.join(UPLOAD_DIR, storedName);
  fs.writeFileSync(absolutePath, buffer);

  return `/uploads/${storedName}`;
}

function resolvePublicPath(urlPathname) {
  const requestedPath = urlPathname === "/" ? "/index.html" : urlPathname;
  const safePath = path.normalize(requestedPath).replace(/^(\.\.[/\\])+/, "");
  const filePath = path.join(PUBLIC_DIR, safePath);

  if (!filePath.startsWith(PUBLIC_DIR)) {
    return null;
  }

  return filePath;
}

async function handleApi(req, res, parsedUrl) {
  const pathname = parsedUrl.pathname;
  const data = readData();

  if (req.method === "GET" && pathname === "/api/health") {
    sendJson(res, 200, { status: "ok", date: new Date().toISOString() });
    return true;
  }

  if (req.method === "GET" && pathname === "/api/session") {
    const { user } = getSessionContext(req, data);
    sendJson(res, 200, {
      authenticated: Boolean(user),
      user: sanitizeUser(user)
    });
    return true;
  }

  if (req.method === "POST" && pathname === "/api/auth/login") {
    const body = await parseBody(req);
    const provider = sanitizeText(body.provider, 20).toLowerCase();
    const displayName = sanitizeText(body.displayName, 60);
    const email = sanitizeText(body.email, 120).toLowerCase();

    if (!["google", "facebook"].includes(provider)) {
      sendJson(res, 400, { error: "Provider must be google or facebook." });
      return true;
    }

    if (!displayName || !email.includes("@")) {
      sendJson(res, 400, { error: "Display name and valid email are required." });
      return true;
    }

    let user = data.users.find((item) => item.email === email && item.provider === provider);
    if (!user) {
      user = {
        id: getNextId(data.users),
        displayName,
        email,
        provider,
        initials: createInitials(displayName),
        createdAt: new Date().toISOString(),
        lastLoginAt: new Date().toISOString()
      };
      data.users.push(user);
    } else {
      user.displayName = displayName;
      user.initials = createInitials(displayName);
      user.lastLoginAt = new Date().toISOString();
    }

    data.sessions = data.sessions.filter((item) => item.userId !== user.id);
    const token = crypto.randomUUID();
    data.sessions.push({
      id: getNextId(data.sessions),
      userId: user.id,
      token,
      createdAt: new Date().toISOString()
    });

    writeData(data);
    sendJson(
      res,
      200,
      { authenticated: true, user: sanitizeUser(user), accessToken: token },
      {
        "Set-Cookie": serializeCookie("tourism_session", token, {
          maxAge: 60 * 60 * 24 * 30,
          secure: process.env.NODE_ENV === "production"
        })
      }
    );
    return true;
  }

  if (req.method === "POST" && pathname === "/api/auth/logout") {
    const { token } = getSessionContext(req, data);
    if (token) {
      data.sessions = data.sessions.filter((item) => item.token !== token);
      writeData(data);
    }

    sendJson(
      res,
      200,
      { authenticated: false },
      {
        "Set-Cookie": serializeCookie("tourism_session", "", {
          maxAge: 0,
          secure: process.env.NODE_ENV === "production"
        })
      }
    );
    return true;
  }

  if (req.method === "GET" && pathname === "/api/locations") {
    const region = parsedUrl.searchParams.get("region");
    const filtered = region && region !== "All"
      ? data.locations.filter((location) => location.region === region)
      : data.locations;

    sendJson(res, 200, filtered);
    return true;
  }

  if (req.method === "GET" && pathname === "/api/visits") {
    sendJson(res, 200, data.visits);
    return true;
  }

  if (req.method === "POST" && pathname === "/api/visits") {
    const user = requireAuth(req, res, data);
    if (!user) {
      return true;
    }

    const body = await parseBody(req);
    const latitude = Number(body.latitude);
    const longitude = Number(body.longitude);
    const note = sanitizeText(body.note, 180);
    const locationId = body.locationId ? Number(body.locationId) : null;
    const customPlaceName = sanitizeText(body.customPlaceName, 80);

    if (!Number.isFinite(latitude) || !Number.isFinite(longitude)) {
      sendJson(res, 400, { error: "Latitude and longitude are required." });
      return true;
    }

    const nextVisit = {
      id: getNextId(data.visits),
      userId: user.id,
      visitorName: user.displayName,
      note,
      latitude,
      longitude,
      locationId,
      customPlaceName,
      createdAt: new Date().toISOString()
    };

    data.visits.unshift(nextVisit);
    writeData(data);
    sendJson(res, 201, nextVisit);
    return true;
  }

  if (req.method === "GET" && pathname === "/api/feedback") {
    const locationMap = getLocationMap(data.locations);
    const feedback = data.feedback
      .slice()
      .sort((a, b) => new Date(b.createdAt) - new Date(a.createdAt))
      .map((item) => ({
        ...item,
        locationName: locationMap.get(item.locationId)?.name || "General feedback"
      }));

    sendJson(res, 200, feedback);
    return true;
  }

  if (req.method === "POST" && pathname === "/api/feedback") {
    const user = requireAuth(req, res, data);
    if (!user) {
      return true;
    }

    const body = await parseBody(req);
    const rating = Number(body.rating);
    const locationId = Number(body.locationId);
    const message = sanitizeText(body.message, 220);

    if (!Number.isInteger(rating) || rating < 1 || rating > 5) {
      sendJson(res, 400, { error: "Rating must be between 1 and 5." });
      return true;
    }

    if (!message) {
      sendJson(res, 400, { error: "Feedback message is required." });
      return true;
    }

    const newFeedback = {
      id: getNextId(data.feedback),
      userId: user.id,
      name: user.displayName,
      message,
      rating,
      locationId: Number.isInteger(locationId) ? locationId : null,
      createdAt: new Date().toISOString()
    };

    data.feedback.unshift(newFeedback);
    writeData(data);
    sendJson(res, 201, newFeedback);
    return true;
  }

  if (req.method === "GET" && pathname === "/api/comments") {
    const comments = data.comments
      .slice()
      .sort((a, b) => new Date(b.createdAt) - new Date(a.createdAt));

    sendJson(res, 200, comments);
    return true;
  }

  if (req.method === "POST" && pathname === "/api/comments") {
    const user = requireAuth(req, res, data);
    if (!user) {
      return true;
    }

    const body = await parseBody(req);
    const comment = sanitizeText(body.comment, 220);

    if (!comment) {
      sendJson(res, 400, { error: "Comment is required." });
      return true;
    }

    const newComment = {
      id: getNextId(data.comments),
      userId: user.id,
      name: user.displayName,
      provider: user.provider,
      comment,
      createdAt: new Date().toISOString()
    };

    data.comments.unshift(newComment);
    writeData(data);
    sendJson(res, 201, newComment);
    return true;
  }

  if (req.method === "GET" && pathname === "/api/photos") {
    sendJson(res, 200, buildPhotoFeed(data));
    return true;
  }

  if (req.method === "POST" && pathname === "/api/photos") {
    const user = requireAuth(req, res, data);
    if (!user) {
      return true;
    }

    const body = await parseBody(req);
    const locationId = Number(body.locationId);
    const caption = sanitizeText(body.caption, 180);

    if (!Number.isInteger(locationId)) {
      sendJson(res, 400, { error: "Please select a location for the photo." });
      return true;
    }

    if (!data.locations.some((location) => location.id === locationId)) {
      sendJson(res, 400, { error: "Selected location does not exist." });
      return true;
    }

    let photoUrl;
    try {
      photoUrl = saveBase64Image({
        imageData: body.imageData,
        fileName: body.fileName
      });
    } catch (error) {
      sendJson(res, 400, { error: error.message });
      return true;
    }

    const newPhoto = {
      id: getNextId(data.photos),
      userId: user.id,
      locationId,
      caption,
      url: photoUrl,
      createdAt: new Date().toISOString()
    };

    data.photos.unshift(newPhoto);
    writeData(data);
    sendJson(res, 201, newPhoto);
    return true;
  }

  if (req.method === "GET" && pathname === "/api/recommendations") {
    sendJson(res, 200, buildRecommendations(data));
    return true;
  }

  if (req.method === "GET" && pathname === "/api/analytics") {
    sendJson(res, 200, buildAnalytics(data));
    return true;
  }

  if (req.method === "GET" && pathname === "/api/nearest") {
    const latitude = Number(parsedUrl.searchParams.get("lat"));
    const longitude = Number(parsedUrl.searchParams.get("lng"));

    if (!Number.isFinite(latitude) || !Number.isFinite(longitude)) {
      sendJson(res, 400, { error: "lat and lng query parameters are required." });
      return true;
    }

    const nearest = data.locations
      .map((location) => ({
        ...location,
        distanceKm: haversineKm(latitude, longitude, location.latitude, location.longitude)
      }))
      .sort((a, b) => a.distanceKm - b.distanceKm)[0];

    sendJson(res, 200, {
      ...nearest,
      distanceKm: Number(nearest.distanceKm.toFixed(2))
    });
    return true;
  }

  if (req.method === "GET" && pathname === "/api/summary") {
    sendJson(res, 200, {
      analytics: buildAnalytics(data),
      recommendations: buildRecommendations(data),
      regions: ["All", "Luzon", "Visayas", "Mindanao"],
      currentRegion: normalizeRegion(parsedUrl.searchParams.get("region"))
    });
    return true;
  }

  return false;
}

const server = http.createServer(async (req, res) => {
  try {
    const parsedUrl = new URL(req.url, `http://${req.headers.host}`);

    if (parsedUrl.pathname.startsWith("/api/")) {
      const handled = await handleApi(req, res, parsedUrl);
      if (!handled) {
        sendJson(res, 404, { error: "API endpoint not found." });
      }
      return;
    }

    const filePath = resolvePublicPath(parsedUrl.pathname);
    if (!filePath) {
      sendJson(res, 400, { error: "Invalid path." });
      return;
    }

    const requestedExtension = path.extname(parsedUrl.pathname);
    if (fs.existsSync(filePath) && fs.statSync(filePath).isFile()) {
      sendFile(res, filePath);
      return;
    }

    if (requestedExtension) {
      sendJson(res, 404, { error: "File not found." });
      return;
    }

    sendFile(res, path.join(PUBLIC_DIR, "index.html"));
  } catch (error) {
    sendJson(res, 500, { error: error.message || "Unexpected server error." });
  }
});

server.listen(PORT, HOST, () => {
  console.log(`Philippine Tourism Guide System running at http://${HOST}:${PORT}`);
});
