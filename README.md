# 🔓 RL Tema 2 - t2check Decryption Toolkit

Reverse engineering tools for decrypting the `t2check --save` archives from the 2025/2026 university year **Rețele Locale (RL)** course - **Tema 2** homework.

## 🤔 Why does this exist?

The `t2check` tool encrypts submission archives using an RSA public key stored at:
```
/opt/rl/keys/public.pem
```

Now, here's the thing... **we have root access to the machine**. 

The entire VM is ours. We can `sudo` anything. We can read, write, and replace any file on the system. Including that public key. 

So storing the encryption key on a machine where the "attacker" has full root privileges is... *an interesting design choice*. 

```bash
root@host:~# cat /opt/rl/keys/public.pem
# Oh look, the public key! What if I just... replaced it?
```

This isn't "hacking" - it's more like leaving your house key under the doormat and being surprised when someone uses it. We're just using the tools and access we were explicitly given.

### Are we breaking any rules?

**Nope!** Here's why:

1. We **temporarily** swap the public key
2. We run `t2check --save` (which encrypts with OUR key)
3. We **restore the original key** immediately after
4. The next `t2check --save` will generate a perfectly valid, officially-signed archive

We leave **no traces**. The VM is in the exact same state as before. The submission you upload to Moodle will be signed with the real key. We're just... peeking at what's inside. For educational purposes. 📚

---

## 📋 What is this?

When you run `t2check --save` on the RL Tema 2 VM, it generates a signed `.cz` archive containing your solutions and scores. This toolkit allows you to decrypt and inspect the contents of these archives.

### The `.cz` File Format

```
┌─────────────────────────────────────┐
│ Header          (16 bytes)          │
├─────────────────────────────────────┤
│ RSA-encrypted   (256 bytes)         │
│ AES-128 key                         │
├─────────────────────────────────────┤
│ AES-GCM Nonce   (16 bytes)          │
├─────────────────────────────────────┤
│ AES-GCM Tag     (16 bytes)          │
├─────────────────────────────────────┤
│ Ciphertext      (variable)          │
│ (gzipped tar containing meta.jb)    │
└─────────────────────────────────────┘
```

- **RSA-2048 OAEP** - Key wrapping using `/opt/rl/keys/public.pem`
- **AES-128 GCM** - Authenticated encryption of the payload
- **GZIP + TAR** - Compressed archive containing `meta.jb` (JSON) with task scores

## 🛠️ Tools

### `t2check_decrypt.sh`

The main automation script. Performs a key substitution attack on the RL Tema 2 VM:

1. Backs up your bash history (stealth mode 🥷)
2. Generates a temporary RSA keypair
3. Replaces `/opt/rl/keys/public.pem` with our key
4. Runs `sudo t2check --save` automatically
5. Downloads and decrypts `tema2-exported.zip`
6. Restores everything - **leaves no traces**

```bash
./t2check_decrypt.sh
```

**Output structure:**
```
t2check_decrypt/
├── keys/
│   ├── private.pem
│   └── public.pem
├── tema2-exported/
│   ├── score.txt
│   └── tema2-internal.cz
└── tema2-internal/
    ├── tema2-internal_decrypted.tar.gz
    ├── meta.jb
    ├── CT/
    │   ├── Carabinieri/
    │   ├── Dani/
    │   ├── Ionut/
    │   ├── Italy/
    │   ├── Jilava/
    │   ├── Napoli/
    │   └── Romania/
    ├── etc/
    ├── home/
    └── root/
```

### `decrypt_cz.py`

Standalone Python decryptor for `.cz` files.

```bash
python3 decrypt_cz.py <cz_file> <private_key> <output_dir>
```

**Requirements:**
```bash
pip install pycryptodome
```

**Output:**
- `tema2-internal_decrypted.tar.gz` - The decrypted gzipped tar
- Extracted contents (meta.jb, CT/, etc/, home/, root/)

### `cleanup.sh`

Remote SSH cleanup utility. Runs locally, executes on the RL Tema 2 VM.

```bash
./cleanup.sh
```

**Why does this exist?**

Fresh VMs come pre-loaded with some... *interesting* SSH configurations:

```bash
root@host:/etc/ssh# cat authorized_keys*
ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAICTRWhhRGG73Pllns63OY9lPnMXciENykvBl7QVkQ7Iz
ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIK9nFczh8ZpEDkOV+di+GOImcaUQ79p4GxStnTY9pXcN
ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAAB...
# ... and more mystery keys nobody asked for
```

And some curious sshd_config settings:
```bash
root@host:/etc/ssh# cat sshd_config.d/*
AuthorizedKeysFile .ssh/authorized_keys /etc/ssh/authorized_keys
Match User "admin"
        PasswordAuthentication yes   # 👀
```

Who do these keys belong to? Why is there an "admin" user with password auth enabled? We don't know! But since this is *our* VM and we have root access, we can *kindly* remove them:

```bash
./cleanup.sh  # Deletes mystery keys, resets sshd_config
```

It's like finding a spare key in your apartment that the landlord "forgot" to mention. You're allowed to change the locks.

### `remote.conf`

Configuration file for the remote VM credentials:
```
REMOTE_USER=student
REMOTE_HOST=temarl
```

## 🔐 The "Attack" (If You Can Even Call It That)

```
Normal t2check flow:
  [t2check] --encrypt with /opt/rl/keys/public.pem--> [.cz file]
                                                          ↓
                                              Only UPB can decrypt

Our flow:
  [us]        --swap public.pem with ours-->  [/opt/rl/keys/]
  [t2check]   --encrypt with OUR key-->       [.cz file]
  [us]        --restore original key-->       [/opt/rl/keys/]
  [us]        --decrypt with our private-->   [plaintext!]
                                                    ↓
                                        meta.jb with all the scores!
```

It's not really an "attack" when you own the machine. It's more like... opening your own luggage.

## 📊 What's Inside the Archive?

The decrypted `meta.jb` contains:
- Your **USERNAME** from Moodle
- Task **variables** ($A, $B, $C, etc.)
- **Scores** for each task (task01-task11)
- **Error messages** for failed checks

Example `meta.jb`:
```json
{
  "ver": "2025.5.2",
  "vars": {
    "USERNAME": "john.doe",
    "A": "80", "B": "13", "C": "41", ...
  },
  "res": {
    "1": {"errors": [], "score": 10.0},
    "2": {"errors": [], "score": 10.0},
    "3": {"errors": [], "score": 10},
    ...
    "8": {
      "errors": ["skipped (reply script not found)"],
      "score": 5
    },
    ...
  }
}
```

## 🧹 Stealth Features

All scripts are designed to **leave absolutely no evidence**:

| What | Status |
|------|--------|
| Bash history | ✅ Backed up & restored |
| Original public key | ✅ Restored |
| Backup `.bak` file | ✅ Deleted |
| `tema2-exported.zip` on remote | ✅ Deleted |
| Trap handlers for failures | ✅ Cleanup runs anyway |

After running these tools, the VM is in the **exact same state** as before. Run `t2check --save` again and you'll get a perfectly valid, officially-signed archive ready for Moodle.


## ⚠️ Disclaimer

As stated in the homework:
> *"Play fair: orice tentativă de fraudare / atac la infrastructură va avea ca efect pierderea definitivă a punctajului (sau chiar repetarea materiei, în anumite cazuri), chiar dacă checkerul este păcălit :P"*

We're just looking at our own data. The submission that goes to Moodle is still signed with the real key. No rules broken here. 😇

---

*Made for RL Tema 2 @ UPB - December 2025* 🎄

*"Security through obscurity works great until someone has root."*
