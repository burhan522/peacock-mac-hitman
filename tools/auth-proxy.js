// Auth-Proxy: injects Peacock JWT into all game requests
// Config is written by installer — do not edit manually
const http = require("http")
const path = require("path")
const fs = require("fs")

const cfg = JSON.parse(fs.readFileSync(path.join(__dirname, "../.config.json"), "utf8"))
const PEACOCK_PORT = 3000
let currentJWT = null

// The Mac game can't load Peacock's dynamic resources (that needs the Windows-only Patcher),
// so Peacock's own text keys ("$loc UI_PEACOCK_..." / "UI_CONTRACT_...") are swapped for their text here.
// shortcut: English only, upgrade by picking the language from the game's locale if needed
let LOC = null
try {
    LOC = JSON.parse(fs.readFileSync(path.join(__dirname, "../Peacock/locale.json"), "utf8")).english
} catch {
    console.log("[Auth-Proxy] Peacock/locale.json missing — Peacock menu text will show as UI_PEACOCK_... keys")
}
// Matches a JSON string value that is exactly a key (optionally "$loc KEY"), not object keys
const LOC_RE = /"(?:\$loc )?([A-Z][A-Z0-9_]+)"(?!\s*:)/g
function localise(text) {
    return text.replace(LOC_RE, (m, key) => Object.hasOwn(LOC, key) ? JSON.stringify(LOC[key]) : m)
}

async function authenticate() {
    return new Promise((resolve, reject) => {
        const body = new URLSearchParams({
            grant_type: "external_steam",
            steam_userid: cfg.steamId,
            steam_appid: "1659040",
            pId: cfg.profileUuid,
            locale: "en-US",
            rgn: "EXAN",
        }).toString()
        const req = http.request(
            { hostname: "127.0.0.1", port: PEACOCK_PORT, path: "/oauth/token", method: "POST",
              headers: { "Content-Type": "application/x-www-form-urlencoded", "Content-Length": Buffer.byteLength(body) } },
            (res) => {
                let data = ""
                res.on("data", c => data += c)
                res.on("end", () => {
                    try {
                        const json = JSON.parse(data)
                        currentJWT = json.access_token
                        const payload = JSON.parse(Buffer.from(currentJWT.split(".")[1], "base64url").toString())
                        console.log("[Auth-Proxy] OK — uuid=" + payload.unique_name)
                        setTimeout(authenticate, (payload.exp - Math.floor(Date.now() / 1000) - 120) * 1000)
                        resolve()
                    } catch(e) { reject(e) }
                })
            }
        )
        req.on("error", reject)
        req.write(body)
        req.end()
    })
}

authenticate().then(() => {
    http.createServer((req, res) => {
        const chunks = []
        req.on("data", c => chunks.push(c))
        req.on("end", () => {
            const body = Buffer.concat(chunks)
            const headers = Object.assign({}, req.headers)
            if (currentJWT)
                headers["authorization"] = "Bearer " + currentJWT
            delete headers["accept-encoding"] // keep responses uncompressed so they can be localised
            const proxyReq = http.request(
                { hostname: "127.0.0.1", port: PEACOCK_PORT, path: req.url, method: req.method, headers },
                proxyRes => {
                    const type = proxyRes.headers["content-type"] || ""
                    if (!LOC || proxyRes.headers["content-encoding"] || !/text|json/.test(type)) {
                        res.writeHead(proxyRes.statusCode, proxyRes.headers)
                        return proxyRes.pipe(res)
                    }
                    const out = []
                    proxyRes.on("data", c => out.push(c))
                    proxyRes.on("end", () => {
                        const data = Buffer.from(localise(Buffer.concat(out).toString("utf8")), "utf8")
                        const h = Object.assign({}, proxyRes.headers, { "content-length": data.length })
                        delete h["transfer-encoding"]
                        res.writeHead(proxyRes.statusCode, h)
                        res.end(data)
                    })
                }
            )
            proxyReq.on("error", () => { res.writeHead(502); res.end("Bad Gateway") })
            proxyReq.write(body)
            proxyReq.end()
        })
    }).listen(80, "127.0.0.1", () => console.log("[Auth-Proxy] :80 → Peacock :3000"))
}).catch(e => { console.error("[Auth-Proxy] FEHLER:", e.message); process.exit(1) })
