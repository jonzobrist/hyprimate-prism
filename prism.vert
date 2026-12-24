out highp vec2 hypr_uv;
out highp vec3 tint;
flat out int face;

const float PI = 3.14159265358979323846;
const float SOLID_FOCAL = 3.4;
const float ROOM_FOCAL = 0.8125;
const int MAX_SIDES = 12;

const vec2 FACE_UV[6] = vec2[6](
    vec2(0.0, 0.0), vec2(1.0, 0.0), vec2(1.0, 1.0),
    vec2(0.0, 0.0), vec2(1.0, 1.0), vec2(0.0, 1.0));
const int TRI_CORNER[6] = int[6](0, 1, 2, 0, 2, 3);

vec2 unitAngle(float radians) {
    return vec2(sin(radians), cos(radians));
}

vec2 solidVertex(int k, float circumR, float theta) {
    float phi = (float(k) - 0.5) * theta;
    return vec2(circumR * sin(phi), circumR * cos(phi));
}

vec2 roomVertex(int k, float circumR, float theta) {
    float phi = (float(k) - 0.5) * theta;
    return vec2(circumR * sin(phi), -circumR * cos(phi));
}

vec3 solidView(vec2 point, float height, vec2 yaw, vec2 pitch, float eye) {
    float across = yaw.y * point.x - yaw.x * point.y;
    float toward = yaw.x * point.x + yaw.y * point.y;
    return vec3(
        across,
        pitch.y * height + pitch.x * toward,
        pitch.x * height - pitch.y * toward + eye
    );
}

vec4 projectPoint(vec3 point, float focal, float halfHeight) {
    return vec4(
        focal * (hypr_direction < 0.0 ? -1.0 : 1.0) * point.x,
        -focal / halfHeight * point.y,
        0.0,
        point.z
    );
}

void emitDegenerate() {
    gl_Position = vec4(0.0, 0.0, 0.0, 1.0);
    hypr_uv = vec2(0.0);
    tint = vec3(0.0);
    face = -1;
}

void main() {
    int id = gl_VertexID;
    float p = hypr_progress;
    float h = hypr_size.y / hypr_size.x;
    bool backward = hypr_direction < 0.0;

    int n = clamp(sides, 3, MAX_SIDES);
    float fn = float(n);
    float theta = 2.0 * PI / fn;
    float halfTheta = PI / fn;
    float apothem = 1.0 / tan(halfTheta);
    float circumR = 1.0 / sin(halfTheta);

    if (variant == 0) {
        float edge = min(p, 1.0 - p);
        float envelope = sin(PI * edge);
        vec2 yaw = unitAngle(p * theta);
        float tilt = tiltDegrees * PI / 180.0 * envelope;
        vec2 pitch = unitAngle(tilt);

        float fitRetreat = 0.0;
        for (int i = 0; i < MAX_SIDES; ++i) {
            if (i >= n) break;
            vec2 pt = solidVertex(i, circumR, theta);
            for (int j = 0; j < 2; ++j) {
                float height = j == 0 ? -h : h;
                vec3 rotated = solidView(pt, height, yaw, pitch, 0.0);
                float extent = max(abs(rotated.x), abs(rotated.y) / h);
                fitRetreat = max(fitRetreat, -rotated.z - apothem + SOLID_FOCAL * (extent - 1.0));
            }
        }
        float retreat = fitRetreat * envelope;
        float eye = SOLID_FOCAL + apothem + retreat + 2.0 * zoom * envelope;

        // Background fullscreen triangle (ids 0..2)
        if (id < 3) {
            if (envelope == 0.0) {
                emitDegenerate();
                return;
            }
            vec2 pos = id == 0 ? vec2(-1.0, -1.0) : id == 1 ? vec2(3.0, -1.0) : vec2(-1.0, 3.0);
            gl_Position = vec4(pos, 0.0, 1.0);
            hypr_uv = pos;
            tint = vec3(1.0);
            face = 2;
            return;
        }

        // Prism side faces (ids 3..74)
        if (id < 75) {
            int side = (id - 3) / 6;
            if (side >= n) {
                emitDegenerate();
                return;
            }
            int local = (id - 3) % 6;
            int c = TRI_CORNER[local];
            vec2 a = solidVertex(side, circumR, theta);
            vec2 b = solidVertex((side + 1) % n, circumR, theta);

            vec3 eyePlan = vec3(yaw.x * pitch.y * eye, -pitch.x * eye, yaw.y * pitch.y * eye);
            vec2 edgeVector = b - a;
            if (dot(vec2(-edgeVector.y, edgeVector.x), eyePlan.xz - a) <= 0.0) {
                emitDegenerate();
                return;
            }

            vec2 point = (c == 0 || c == 3) ? a : b;
            float height = c < 2 ? h : -h;
            gl_Position = projectPoint(solidView(point, height, yaw, pitch, eye), SOLID_FOCAL, h);
            hypr_uv = FACE_UV[local];
            if (backward) hypr_uv.x = 1.0 - hypr_uv.x;

            vec2 nrm = unitAngle(float(side) * theta);
            float facing = max(0.0, dot(nrm, yaw));
            if (side == 0 || side == 1) {
                float light = mix(0.72, 1.0, facing);
                tint = vec3(light);
                face = side == 0 ? 0 : 1;
            } else {
                vec2 keyDir = unitAngle(p * theta - 0.35);
                float k = max(0.0, dot(nrm, keyDir));
                float light = 0.16 + 0.24 * k + 0.10 * facing;
                tint = light * vec3(0.80, 0.92, 1.0);
                face = 3;
            }
            return;
        }

        // Top or bottom cap fan (ids 75..110)
        if (id < 111) {
            int capIndex = id - 75;
            int cap = capIndex / 3;
            if (cap >= n) {
                emitDegenerate();
                return;
            }
            float eyeHeight = -pitch.x * eye;
            if (abs(eyeHeight) <= h) {
                emitDegenerate();
                return;
            }
            bool crown = eyeHeight > 0.0;
            int corner = capIndex % 3;
            vec2 v0 = solidVertex(cap, circumR, theta);
            vec2 v1 = solidVertex((cap + 1) % n, circumR, theta);
            vec2 point = corner == 0 ? vec2(0.0) : corner == 1 ? v0 : v1;
            float height = crown ? h : -h;
            gl_Position = projectPoint(solidView(point, height, yaw, pitch, eye), SOLID_FOCAL, h);
            hypr_uv = corner == 0 ? vec2(0.0, 0.0) : vec2(1.0, 0.0);
            tint = crown ? vec3(0.18, 0.23, 0.28) : vec3(0.13, 0.17, 0.21);
            face = 4;
            return;
        }

        emitDegenerate();
        return;
    }

    // variant == 1: inside-out N-sided prism room
    if (id < 3) {
        emitDegenerate();
        return;
    }

    float edge = min(p, 1.0 - p);
    float turnEdge = edge * edge * edge * (10.0 + edge * (-15.0 + 6.0 * edge));
    float turnP = p <= 0.5 ? turnEdge : (1.0 - turnEdge);
    vec2 yaw = unitAngle(turnP * theta);
    float arcEnvelope = 4.0 * p * (1.0 - p);
    float reveal = arcEnvelope * arcEnvelope;
    float rear = mix(0.22 * apothem, 0.84 * apothem, zoom);
    float radius = mix(apothem - ROOM_FOCAL, -rear, reveal);
    vec2 eye = vec2(yaw.x * radius, -yaw.y * radius);
    vec2 pitch = unitAngle(tiltDegrees * PI / 180.0 * reveal);
    float guard = reveal * 0.125 / min(hypr_target_size.x, hypr_target_size.y);

    if (id < 75) {
        int side = (id - 3) / 6;
        if (side >= n) {
            emitDegenerate();
            return;
        }
        int local = (id - 3) % 6;
        int c = TRI_CORNER[local];
        vec2 a = roomVertex(side, circumR, theta);
        vec2 b = roomVertex((side + 1) % n, circumR, theta);
        vec2 point = (c == 0 || c == 3) ? a : b;
        float height = c < 2 ? h : -h;

        vec2 middle = (a + b) * 0.5;
        point += (point - middle) * guard;
        height += height * guard;

        float across = point.x - eye.x;
        float toward = point.y - eye.y;
        float depth = yaw.x * across - yaw.y * toward;
        vec3 camera = vec3(
            yaw.y * across + yaw.x * toward,
            pitch.y * height - pitch.x * depth,
            pitch.y * depth + pitch.x * height
        );
        gl_Position = projectPoint(camera, ROOM_FOCAL, h);
        hypr_uv = FACE_UV[local];
        if (backward) hypr_uv.x = 1.0 - hypr_uv.x;
        hypr_uv += (hypr_uv - 0.5) * guard;

        if (side == 0) {
            tint = vec3(1.0);
            face = 0;
        } else if (side == 1) {
            tint = vec3(1.0);
            face = 1;
        } else {
            float shade = (c == 0 || c == 3) ? 0.90 : 0.76;
            tint = vec3(0.24, 0.27, 0.30) * shade;
            face = 3;
        }
        return;
    }

    // Floor fan (ids 75..110) and ceiling fan (ids 111..146)
    bool isCeiling = id >= 111;
    int capIndex = isCeiling ? (id - 111) : (id - 75);
    int cap = capIndex / 3;
    if (cap >= n) {
        emitDegenerate();
        return;
    }
    int corner = capIndex % 3;
    vec2 v0 = roomVertex(cap, circumR, theta);
    vec2 v1 = roomVertex((cap + 1) % n, circumR, theta);
    vec2 point = corner == 0 ? vec2(0.0) : corner == 1 ? v0 : v1;
    float height = isCeiling ? h : -h;
    point += point * guard;

    float across = point.x - eye.x;
    float toward = point.y - eye.y;
    float depth = yaw.x * across - yaw.y * toward;
    vec3 camera = vec3(
        yaw.y * across + yaw.x * toward,
        pitch.y * height - pitch.x * depth,
        pitch.y * depth + pitch.x * height
    );
    gl_Position = projectPoint(camera, ROOM_FOCAL, h);
    hypr_uv = corner == 0 ? vec2(0.0, 0.0) : vec2(1.0, 0.0);
    tint = isCeiling ? vec3(0.16, 0.18, 0.21) : vec3(0.28, 0.31, 0.34);
    face = 4;
}
