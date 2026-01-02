# One Piece Downloader and Upscaler


## Download files as pdf
```
python3 onepiece.py
```

## Combine the pdfs

```
python3 combine_pdfs.py
```

## Upscale a PDF

```
./upscale_pdf.zsh -b waifu2x-ncnn-vulkan-20250915-macos/waifu2x-ncnn-vulkan "<path>.pdf"
```


### waifu2x-ncnn-vulkan setup (macOS M1) + how to pass it to upscale_pdf.zsh

#### 1) Download
1.	Go to the GitHub Releases page for nihui/waifu2x-ncnn-vulkan.
2.	Download the macOS zip (the one that ends with -macos.zip).

#### 2) Unzip somewhere

Example: ~/tools
```
mkdir -p ~/tools
cd ~/tools
unzip ~/Downloads/waifu2x-ncnn-vulkan-*-macos.zip -d waifu2x
```
You should now have:
- ~/tools/waifu2x/waifu2x-ncnn-vulkan
- ~/tools/waifu2x/models-cunet (and maybe other models-* folders)

Quick check:
```
ls -1 ~/tools/waifu2x | head
ls -1 ~/tools/waifu2x | grep -i "^models"
```
#### 3) Make it runnable (macOS security)

xattr -dr com.apple.quarantine ~/tools/waifu2x
chmod +x ~/tools/waifu2x/waifu2x-ncnn-vulkan

#### 4) Run your script and pass the binary path
```
./upscale_pdf.zsh \
  -b ~/tools/waifu2x/waifu2x-ncnn-vulkan \
  ~/Downloads/onepiece/chapter_831.pdf
```