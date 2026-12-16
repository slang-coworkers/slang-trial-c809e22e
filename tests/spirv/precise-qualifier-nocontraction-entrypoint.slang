// Regression test (follow-up to #12198): the per-variable `precise` qualifier must
// also seed `NoContraction` when it sits on an entry-point OUTPUT rather than a
// local: on an `out` parameter (with or without a system-value semantic) and on a
// struct member returned from the entry point. The backward value-flow walk used to
// seed only from `IRPreciseDecoration`s that survived inside a function body, and the
// entry-point legalization drops the qualifier from the replaced `out` parameter,
// while a precise struct member lowers its qualifier onto the module-scope struct
// key -- so in both shapes nothing seeded the cone and the arithmetic stayed
// contraction-eligible. Each case pins the exact count: the fmul/fadd feeding the
// precise output are decorated (exactly two ops) and nothing else is.

//TEST:SIMPLE(filecheck=OUT_PARAM): -target spirv-asm -entry vertOutParam -stage vertex
//TEST:SIMPLE(filecheck=STRUCT_STORE): -target spirv-asm -entry vertStructStore -stage vertex
//TEST:SIMPLE(filecheck=STRUCT_INIT): -target spirv-asm -entry vertStructInit -stage vertex

struct VSIn
{
    float3 pos    : POSITION;
    float3 scale  : SCALE;
    float3 offset : OFFSET;
};

// `precise` on the `out` parameter: the fmul/fadd that flow into the store to
// `outPos` must be decorated even though `p` itself is not qualified.
[shader("vertex")]
void vertOutParam(VSIn input, out precise float4 outPos : SV_Position)
{
    float3 p = input.pos * input.scale + input.offset;
    outPos = float4(p, 1.0);
}
//OUT_PARAM-COUNT-2: OpDecorate %{{[A-Za-z0-9_]+}} NoContraction
//OUT_PARAM-NOT: OpDecorate %{{.*}} NoContraction
//OUT_PARAM: OpFMul %v3float
//OUT_PARAM: OpFAdd %v3float

struct VSOut
{
    precise float4 pos : SV_Position;
};

// `precise` on the struct member, field-store shape: the value written into the
// precise field `o.pos` flows out through the return value, so its contributing
// arithmetic must be decorated.
[shader("vertex")]
VSOut vertStructStore(VSIn input)
{
    VSOut o;
    float3 p = input.pos * input.scale + input.offset;
    o.pos = float4(p, 1.0);
    return o;
}
//STRUCT_STORE-COUNT-2: OpDecorate %{{[A-Za-z0-9_]+}} NoContraction
//STRUCT_STORE-NOT: OpDecorate %{{.*}} NoContraction
//STRUCT_STORE: OpFMul %v3float
//STRUCT_STORE: OpFAdd %v3float

// `precise` on the struct member, whole-aggregate-construction shape: the field
// value reaches the return value through the aggregate's initializer, so the walk
// must follow the member out of the constructed struct.
[shader("vertex")]
VSOut vertStructInit(VSIn input)
{
    VSOut o = { float4(input.pos * input.scale + input.offset, 1.0) };
    return o;
}
//STRUCT_INIT-COUNT-2: OpDecorate %{{[A-Za-z0-9_]+}} NoContraction
//STRUCT_INIT-NOT: OpDecorate %{{.*}} NoContraction
//STRUCT_INIT: OpFMul %v3float
//STRUCT_INIT: OpFAdd %v3float
