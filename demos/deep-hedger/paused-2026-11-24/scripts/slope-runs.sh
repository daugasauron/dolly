#!/bin/bash
# The candidates of the owner's question 4 on one replayed chain: NAME GUI MOJO, one after another.
cd /home/daug/dev/dolly/work/dh-ui || exit 1
E=build/dh-ui-evidence
while read name gui mojo; do
  cp $E/edits/$gui demos/deep-hedger/dh-gui.cpp; cp $E/edits/$mojo demos/deep-hedger/dh-fit.mojo
  $E/experiment.sh r-$name > $E/experiment-r-$name.log 2>&1
  echo "$name $(tail -1 $E/experiment-r-$name.log)"
done <<LIST
t1 dh-gui.tails.cpp dh-fit.t1.mojo
t10 dh-gui.tails.cpp dh-fit.t10.mojo
t10sided dh-gui.tails.cpp dh-fit.t10sided.mojo
LIST
