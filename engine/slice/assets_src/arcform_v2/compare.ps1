Add-Type -AssemblyName System.Drawing
$assetRoot = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../../out/assets'))
$outputFolder = Join-Path $assetRoot 'arcform_v2'
$canvas = [Drawing.Bitmap]::new(2260, 4022)
$graphics = [Drawing.Graphics]::FromImage($canvas)
$graphics.Clear([Drawing.Color]::FromArgb(26, 29, 33))
$graphics.TextRenderingHint = [Drawing.Text.TextRenderingHint]::AntiAliasGridFit
$titleFont = [Drawing.Font]::new('Segoe UI', 27, [Drawing.FontStyle]::Bold)
$labelFont = [Drawing.Font]::new('Segoe UI', 20, [Drawing.FontStyle]::Regular)
$white = [Drawing.Brushes]::WhiteSmoke
$grey = [Drawing.Brushes]::Silver
$graphics.DrawString('MINE CART  |  Arcform native modelling', $titleFont, $white, 20, 15)
$graphics.DrawString('Identical cameras and lighting.  v1: generated polygons.  v2: primitives and mesh tools.', $labelFont, $grey, 20, 58)
$rows = @(
    @('mine_cart.png', 'THREE-QUARTER', 1000),
    @('mine_cart_front.png', 'FRONT', 900),
    @('mine_cart_side.png', 'SIDE', 850),
    @('mine_cart_wheel.png', 'WHEEL DETAIL', 900)
)
$rowY = 110
foreach ($row in $rows) {
    $graphics.DrawString(('v1  |  ' + $row[1]), $labelFont, $grey, 20, $rowY)
    $graphics.DrawString(('v2  |  ' + $row[1]), $labelFont, $white, 1140, $rowY)
    $rowY += 42
    $columnX = 20
    foreach ($version in @('arcform', 'arcform_v2')) {
        $frame = [Drawing.Image]::FromFile((Join-Path (Join-Path $assetRoot $version) $row[0]))
        $frameX = $columnX + [int]((1100 - $frame.Width) / 2)
        $rectangle = [Drawing.Rectangle]::new($frameX, $rowY, $frame.Width, $frame.Height)
        $graphics.DrawImage($frame, $rectangle, 0, 0, $frame.Width, $frame.Height, [Drawing.GraphicsUnit]::Pixel)
        $frame.Dispose()
        $columnX += 1120
    }
    $rowY += [int]$row[2] + 20
}
$canvas.Save((Join-Path $outputFolder 'compare.png'), [Drawing.Imaging.ImageFormat]::Png)
$graphics.Dispose()
$canvas.Dispose()
$titleFont.Dispose()
$labelFont.Dispose()
Write-Output (Join-Path $outputFolder 'compare.png')
