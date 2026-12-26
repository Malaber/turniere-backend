# Keep reachable code intact so R8 cannot inline a JNI loader past the check.
# A new caller must restore graphics-path packaging before it can ship.
-keep,allowshrinking class androidx.graphics.path.** { *; }
-checkdiscard class androidx.graphics.path.** { *; }
