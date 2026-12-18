ID=fd01; TOPIC=foundations; LEVEL=easy; TYPE=do; TIME=10
TITLE="Find your way around: follow the trail to a code word"
DESC="You have just logged in to a new server and need to learn to move around.
Someone left a trail of notes for you. It starts at /home/admin/welcome/README.txt
and leads through several nested folders. Some notes are in hidden files (names
starting with a dot), which a plain 'ls' does not show.

Task: follow the trail until you find the CODE WORD, then write only that word
to /home/admin/mysolution (one line).

Check: sadcheck

Commands that help:
  pwd        show which directory you are in
  ls -la     list files, including hidden ones, with details
  cd DIR     go into a directory (cd .. goes up, cd alone goes home)
  cat FILE   print a file's contents"
HINTS=("Start with: cd ~/welcome; ls -la; cat README.txt. Each note names the next folder.")
SOLUTION="Navigation is the base skill: 'pwd' tells you where you are, 'cd' moves, 'ls -la' shows
everything (the -a includes hidden dotfiles, the -l shows details) and 'cat' prints a file.
Follow each note: README.txt -> ~/welcome/projects/.note -> .../alpha/beta/.final. Then
echo WORD > ~/mysolution (the > sends output into a file)."
setup() {
  local w; w="$(shuf -n1 -e falcon walnut copper meadow harbor lantern otter quartz)-$(shuf -i 100-999 -n1)"
  local d=/home/admin/welcome
  rm -rf "$d"; mkdir -p "$d/projects/alpha/beta" "$d/docs" "$d/projects/gamma"
  echo "Welcome! The next note is a hidden file inside the 'projects' folder." > "$d/README.txt"
  echo "Not this one. Try the hidden file in projects." > "$d/docs/README.txt"
  echo "Nice. Next: go into 'alpha', then into 'beta'. The last note is hidden there." > "$d/projects/.note"
  echo "Wrong folder. The trail goes through alpha." > "$d/projects/gamma/README.txt"
  echo "The code word is: $w" > "$d/projects/alpha/beta/.final"
  chown -R admin: "$d"
  expect "$w"
}
check() { check_answer; }
solve() { grep -o 'is: .*' welcome/projects/alpha/beta/.final | cut -c5- > mysolution; }
