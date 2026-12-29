"""Python mirror of GolfSim/Physics/BallFlight.swift, used to tune the
coefficients against published launch-monitor averages. Run: python3 flight_model_check.py"""
import math
M = 0.04593; R = 0.021335; A = math.pi * R * R; RHO = 1.204; G = 9.81

def coeffs(S, v):
    cd = 0.25 + 0.20 * S - 0.0012 * max(0.0, v - 50.0)
    cl = min(0.32, 0.02 + 1.5 * S)
    return cd, cl

def sim(v0, la, rpm, tilt=0.0, hla=0.0, dt=0.002):
    la = math.radians(la); hla = math.radians(hla); tilt = math.radians(tilt)
    vx = v0 * math.cos(la) * math.cos(hla); vy = v0 * math.sin(la); vz = v0 * math.cos(la) * math.sin(hla)
    x = y = z = 0.0; t = 0.0; w0 = rpm * 2 * math.pi / 60; apex = 0.0
    ax = (0.0, -math.sin(tilt), math.cos(tilt))
    while t < 20:
        w = w0 * math.exp(-t / 25.0)
        v = math.sqrt(vx * vx + vy * vy + vz * vz)
        cd, cl = coeffs(R * w / v, v)
        q = 0.5 * RHO * A * v * v
        ux, uy, uz = vx / v, vy / v, vz / v
        lx = ax[1] * uz - ax[2] * uy; ly = ax[2] * ux - ax[0] * uz; lz = ax[0] * uy - ax[1] * ux
        ln = math.sqrt(lx * lx + ly * ly + lz * lz) or 1
        fx = -q * cd * ux + q * cl * lx / ln
        fy = -q * cd * uy + q * cl * ly / ln - M * G
        fz = -q * cd * uz + q * cl * lz / ln
        nx, ny, nz = x + vx * dt, y + vy * dt, z + vz * dt
        nvx, nvy, nvz = vx + fx / M * dt, vy + fy / M * dt, vz + fz / M * dt
        t += dt
        if ny < 0 and vy < 0:
            f = y / (y - ny); x += (nx - x) * f; z += (nz - z) * f
            break
        x, y, z, vx, vy, vz = nx, ny, nz, nvx, nvy, nvz
        apex = max(apex, y)
    return x / 0.9144, apex / 0.9144, z / 0.9144, t

if __name__ == "__main__":
    mph = 0.44704
    checks = [("tour driver", 167, 10.9, 2686, 275), ("tour 7 iron", 120, 16.3, 7097, 172),
              ("tour PW", 102, 24.2, 9304, 136), ("Paul driver guess", 130, 13, 2900, 200),
              ("Paul 7 iron guess", 107, 17, 6800, 150)]
    for name, v, la, rpm, target in checks:
        c, a, l, t = sim(v * mph, la, rpm)
        print(f"{name:18s} carry {c:5.0f} yd (reference ~{target}) apex {a:3.0f} yd")
