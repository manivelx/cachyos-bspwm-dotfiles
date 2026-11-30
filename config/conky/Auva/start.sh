#!/bin/bash

killall conky
sleep 2s
		
conky -c $HOME/.config/conky/Auva/Auva.conf &> /dev/null &
conky -c $HOME/.config/conky/Auva/Auva2.conf >> "$HOME/.cache/conky-auva2.log" 2>&1 &
