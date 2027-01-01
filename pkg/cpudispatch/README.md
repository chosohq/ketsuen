# cpudispatch

Select a Blood implementation once, before starting workers. No host
capabilities, compiler intrinsics or dependencies. With Blood 0.0.28, set
`REV` to a full commit from this repository and run in your own package:

```sh
blood pkg add "github:chosohq/ketsuen@$REV" --path pkg/cpudispatch
```

`cpudispatch.x86_64` takes a callback from glibc leaf **index** to
`Option<[u32; 4]>` (EAX, EBX, ECX, EDX). Supply the OS-enabled words, **not**
the hardware advertising bits. Indexes 0, 1 and 2 correspond to CPUID
leaves 1, 7 and 0x80000001. Return `.None` when unavailable; the result
defaults to `.Generic`. If you already have those registers, call
`cpudispatch.from_words(ecx1, ebx7, ecx_ext1)` directly.

For Linux x64 with glibc 2.33+, the following application provides the
probe. Declare `ffi: Ffi { symbols: ["__x86_get_cpuid_feature_leaf"] }`
and `caps: [.Stdio]` on the application, not the fetched dependency.
Build the host with `BLOOD_CPU=generic`. Never compile the entire host
for the faster target: it must be safe to execute before taking the branch.

```blood
namespace demo

@repr(C)
@derive(Copy)
priv struct Features {
    priv reported: [u32; 4]
    priv enabled: [u32; 4]
}

priv extern service Cpu {
    fn leaf(index: u32) -> Option<std.ffi.Ptr<Features>> = "__x86_get_cpuid_feature_leaf"
}

pub fn main() needs { std.sys.Stdio } {
    let target = provide { Cpu, std.Unsafe } {
        cpudispatch.x86_64 { index =>
            let .Some(leaf) = Cpu.leaf(index) else { return .None }
            .Some(leaf.read().enabled)
        }
    }
    match target {
        .Generic => std.sys.Stdio.eprintln("generic"),
        .X86_64_v3 => std.sys.Stdio.eprintln("v3"),
    }
}
```

Blood does not let fetched packages dereference raw pointers. The
[local binding](../../linux/host/clone.blood) reads just the three
[glibc records](https://github.com/bminor/glibc/blob/glibc-2.39/sysdeps/x86/sys/platform/x86.h)
and keeps that capability out of the workers. The selector requires
SSE3, SSSE3, FMA, CMPXCHG16B, SSE4.1, SSE4.2, MOVBE, POPCNT, XSAVE,
OSXSAVE, AVX, F16C, BMI1, AVX2, BMI2, LAHF/SAHF and LZCNT. It assumes
an x86-64 baseline; it doesn't identify the host architecture itself.

See the [build](../../scripts/build) and [host](../../linux/host) for
an example of linking a Blood static library with its own runtime prefix.
The selector doesn't generate code or make arbitrary functions safe on
other CPUs. Licensed under [Apache-2.0](../../LICENSE).
