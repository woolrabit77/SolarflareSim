# Godot compatibility implementation

The PCG32 state transition, seeding, floating-point sampling and Box–Muller evaluation order in sim-core/src/rng.rs follow the sources below. This Rust implementation uses wrapping integers and Rust floating-point operations. The standard-precision Godot build is the compatibility target.

- Godot commit ed1daf0bf001b61586d9930840f2f1394092c079, core/math/random_number_generator.h, core/math/random_pcg.h and core/math/random_pcg.cpp.
- The same commit, thirdparty/misc/pcg.h and thirdparty/misc/pcg.cpp, PCG32 by M. E. O'Neill.

Source links are recorded in the [implementation report](../docs/rust-headless/field-source-result.md). Godot supplies the following MIT notice. PCG32's Apache 2.0 license accompanies this file as LICENSE-PCG-APACHE-2.0.txt.

Copyright (c) 2014-present Godot Engine contributors (see AUTHORS.md).
Copyright (c) 2007-2014 Juan Linietsky, Ariel Manzur.

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions.

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.

PCG source attribution

Really minimal PCG32 code, (c) 2014 M. E. O'Neill, pcg-random.org. Licensed under Apache License 2.0.
