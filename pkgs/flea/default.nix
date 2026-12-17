package:
package.overrideAttrs (old: {
  patches = (old.patches or [ ]) ++ [ ./system-icons.patch ];
})
