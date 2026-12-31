#if os(iOS) || os(macOS)
    /// The program of the graphics processor. It is a text, so each build of the package has it without a Metal step.
    ///
    /// A line of plastic is a flat strip with four corners that always looks at the eye.
    /// The light on the strip follows an ellipse, so it looks like a round bead and needs few points.
    enum LayerShader {
        static let source = """
        #include <metal_stdlib>
        using namespace metal;

        struct Line {
            packed_ushort2 start, end;
            ushort top;
            uchar width, height, kind, filament;
        };

        struct Scene {
            float4x4 matrix;
            float4 eye;
            // Pixels for one mm, the number of layers in one strip, and the lines with a list (1) or without (0).
            float scale;
            float layers;
            uint hasList;
            uint byFilament;
        };

        struct Bead {
            float4 position [[position]];
            float across;
            float3 color;
            float3 side;
            float3 face;
            float detail;
        };

        // Above it, the light of a side; below it, the light of a top.
        constant bool isFlat[12] = {
            false, false, true, true, true, true, true, false, true, true, false, false
        };

        vertex Bead beadVertex(
            uint corner [[vertex_id]], uint number [[instance_id]],
            device const Line *lines [[buffer(0)]], device const uint *list [[buffer(1)]],
            constant Scene &scene [[buffer(2)]], constant float4 *colors [[buffer(3)]]
        ) {
            Bead out;
            Line line = lines[scene.hasList ? list[number] : number];
            uint kind = min(uint(line.kind), 11u);
            uint filament = min(uint(line.filament), 31u);
            float4 color = colors[scene.byFilament ? 12 + filament : kind];
            if (colors[kind].a == 0 || colors[12 + filament].a == 0) {
                out.position = float4(2, 2, 2, 1);
                return out;
            }
            float height = float(line.height) * 0.01 * scene.layers;
            float width = float(line.width) * 0.01;
            float2 a = float2(line.start) * 0.01, b = float2(line.end) * 0.01;
            float2 along = b - a;
            float size = length(along);
            along = size > 0.0001 ? along / size : float2(1, 0);
            float3 flat = float3(-along.y, along.x, 0);
            float3 eye = scene.eye.xyz;
            float3 side = cross(float3(along, 0), eye);
            // A line that points at the eye has no side.
            side = length(side) > 0.05 ? normalize(side) : flat;
            float reach = length(float2(dot(side, flat) * width, side.z * height)) * 0.5;
            float across = corner & 1 ? 1 : -1;
            float2 end = corner & 2 ? b + along * width * 0.5 : a - along * width * 0.5;
            float3 place = float3(end, float(line.top) * 0.01 - height * 0.5) + side * across * reach;
            out.position = scene.matrix * float4(place, 1);
            out.across = across;
            out.color = color.rgb;
            out.side = side;
            // Many beads in one pixel look like one surface, and the light is the light of this surface.
            float facing = dot(flat, eye);
            out.face = isFlat[kind] ? float3(0, 0, 1) : normalize(flat * (facing < 0 ? -1 : 1) + float3(0, 0, 0.15));
            out.detail = saturate((reach * 2 * scene.scale - 1.5) / 4);
            return out;
        }

        fragment float4 beadFragment(Bead in [[stage_in]], constant Scene &scene [[buffer(2)]]) {
            float3 eye = scene.eye.xyz;
            float3 bead = in.side * in.across + eye * sqrt(max(1 - in.across * in.across, 0.0));
            float3 normal = normalize(mix(in.face, bead, in.detail * 0.75));
            // The lamp is above the left shoulder of the person.
            float3 left = normalize(cross(eye, abs(eye.z) > 0.99 ? float3(0, 1, 0) : float3(0, 0, 1)));
            float3 lamp = normalize(eye * 0.6 + left * 0.5 + float3(0, 0, 0.9));
            float light = 0.62 + 0.46 * saturate(dot(normal, lamp));
            float shine = pow(saturate(dot(normal, normalize(lamp + eye))), 24) * 0.10;
            return float4(saturate(in.color * light + 0.02 + shine), 1);
        }

        struct Flat {
            float4 position [[position]];
            float4 color;
        };

        struct FlatPoint {
            packed_float3 place;
            packed_float4 color;
        };

        vertex Flat flatVertex(
            uint number [[vertex_id]], device const FlatPoint *points [[buffer(0)]],
            constant Scene &scene [[buffer(2)]]
        ) {
            Flat out;
            out.position = scene.matrix * float4(float3(points[number].place), 1);
            out.color = float4(points[number].color);
            return out;
        }

        fragment float4 flatFragment(Flat in [[stage_in]]) {
            return in.color;
        }
        """
    }
#endif
